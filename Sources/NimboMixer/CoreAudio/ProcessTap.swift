import AudioToolbox
import CoreAudio
import Foundation

/// Intercepta o áudio de um conjunto de processos (via Core Audio Process Tap),
/// silencia a saída original e o reproduz no dispositivo de saída com ganho próprio.
///
/// Fluxo:  app ──► tap (mutedWhenTapped) ──► aggregate device [tap + saída] ──► IOProc (× ganho) ──► alto-falante
final class ProcessTap {
    private(set) var processObjectIDs: [AudioObjectID]
    let outputDeviceID: AudioDeviceID

    /// Ganho alvo (0...AppSetting.maxVolume). Lido no thread de áudio em tempo real; Float é atômico em arm64/x86_64.
    var targetGain: Float {
        get { gainBox.target }
        set { gainBox.target = max(0, min(newValue, AppSetting.maxVolume)) }
    }

    /// Descrição do layout de streams (para diagnóstico).
    private(set) var layoutDescription = ""
    /// Pico recente de cada canal de saída (0...1), para diagnóstico / medidor.
    var outputPeaks: (left: Float, right: Float) { (gainBox.peakL, gainBox.peakR) }
    var lastFrameCounts: (input: Int, output: Int) { (gainBox.lastInFrames, gainBox.lastOutFrames) }

    private let gainBox = GainBox()
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private let tapUUID = UUID()
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    /// Muda para `.muted` enquanto suspenso: sem o IOProc lendo, `.mutedWhenTapped` deixaria o
    /// app tocar direto em 100% quando voltasse a tocar, até o tap retomar.
    private var muteBehavior: CATapMuteBehavior = .mutedWhenTapped
    /// IOProc parado: o app está em silêncio e o dispositivo de saída pode descansar.
    private(set) var isSuspended = false

    /// `suspended`: nasce como depois de `setSuspended(true)`, sem ligar o dispositivo de saída.
    init(processObjectIDs: [AudioObjectID], outputDeviceID: AudioDeviceID, gain: Float, suspended: Bool = false) throws {
        self.processObjectIDs = processObjectIDs
        self.outputDeviceID = outputDeviceID
        gainBox.target = gain
        gainBox.current = gain
        isSuspended = suspended
        muteBehavior = suspended ? .muted : .mutedWhenTapped
        do {
            try start()
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    private func start() throws {
        // 1. Tap dos processos, silenciando o som original.
        let description = makeDescription(processObjectIDs)

        var tap = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(description, &tap), "AudioHardwareCreateProcessTap")
        tapID = tap

        // 2. Aggregate device privado: saída atual + tap como entrada.
        let outputUID = try AudioDevices.uid(of: outputDeviceID)
        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Nimbo Mixer Aggregate",
            kAudioAggregateDeviceUIDKey: "com.lancaabruno.nimbo.mixer.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outputUID],
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                ],
            ],
        ]
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        try check(
            AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &aggregate),
            "AudioHardwareCreateAggregateDevice"
        )
        aggregateID = aggregate

        // O aggregate expõe na entrada os streams do próprio dispositivo de saída
        // (ex.: microfone do headset) ANTES dos streams do tap. Só queremos os do tap.
        let tapFormat = try? tap.read(
            AudioObjectPropertyAddress(kAudioTapPropertyFormat), default: AudioStreamBasicDescription()
        )
        let tapChannels = max(Int(tapFormat?.mChannelsPerFrame ?? 2), 1)
        let inputStreams = AudioDevices.streamChannels(of: aggregate, scope: kAudioObjectPropertyScopeInput)
        let firstTapBuffer = Self.firstTapBuffer(inputStreams: inputStreams, tapChannels: tapChannels)
        gainBox.firstTapBuffer = firstTapBuffer
        layoutDescription = "tap=\(tapChannels)ch entrada=\(inputStreams) primeiroBufferDoTap=\(firstTapBuffer) "
            + "saída=\(AudioDevices.streamChannels(of: aggregate, scope: kAudioObjectPropertyScopeOutput)) "
            + "tapRate=\(tapFormat?.mSampleRate ?? 0) tapFlags=\(tapFormat?.mFormatFlags ?? 0) "
            + "aggRate=\((try? aggregate.read(AudioObjectPropertyAddress(kAudioDevicePropertyNominalSampleRate), default: Float64(0))) ?? 0)"

        // 3. IOProc: copia entrada (tap) → saída aplicando o ganho.
        let gainBox = self.gainBox
        var procID: AudioDeviceIOProcID?
        try check(
            AudioDeviceCreateIOProcIDWithBlock(&procID, aggregate, nil) { _, inInput, _, outOutput, _ in
                ProcessTap.render(input: inInput, output: outOutput, gain: gainBox)
            },
            "AudioDeviceCreateIOProcIDWithBlock"
        )
        ioProcID = procID

        // Desliga os streams de entrada que não são do tap (evita abrir o microfone).
        if let procID, firstTapBuffer > 0 {
            Self.disableInputStreams(before: firstTapBuffer, total: inputStreams.count, device: aggregate, procID: procID)
        }

        if !isSuspended { try check(AudioDeviceStart(aggregate, procID), "AudioDeviceStart") }
    }

    private func makeDescription(_ ids: [AudioObjectID]) -> CATapDescription {
        let description = CATapDescription(stereoMixdownOfProcesses: ids)
        description.uuid = tapUUID
        description.muteBehavior = muteBehavior
        description.isPrivate = true
        description.name = "Nimbo Mixer Tap"
        return description
    }

    /// Troca a lista de processos do tap sem recriá-lo (ex.: o navegador abriu um processo novo).
    /// Lança se o sistema não aceitar; aí o chamador recria o tap.
    func updateProcesses(_ ids: [AudioObjectID]) throws {
        let address = AudioObjectPropertyAddress(kAudioTapPropertyDescription)
        guard tapID.isPropertySettable(address) else {
            throw CoreAudioError(status: kAudioHardwareUnsupportedOperationError, context: "Atualizar processos do tap")
        }
        var mutableAddress = address
        var description: CATapDescription? = makeDescription(ids)
        let status = withUnsafeMutablePointer(to: &description) {
            AudioObjectSetPropertyData(tapID, &mutableAddress, 0, nil, UInt32(MemoryLayout<CATapDescription?>.size), $0)
        }
        try check(status, "Atualizar processos do tap")
        processObjectIDs = ids
    }

    /// Para o IOProc enquanto o app não toca. Um aggregate rodando mantém o hardware de áudio
    /// e um thread de tempo real acordados o tempo todo, mesmo copiando silêncio.
    /// Antes de parar, silencia o app de vez (`.muted`): se ele voltar a tocar antes de
    /// `setSuspended(false)`, sai silêncio por alguns milissegundos, nunca o volume cheio.
    /// Sem conseguir trocar o modo de mudo, continua rodando como antes.
    func setSuspended(_ suspended: Bool) {
        guard suspended != isSuspended, aggregateID != kAudioObjectUnknown, let procID = ioProcID else { return }
        if suspended {
            guard setMuteBehavior(.muted) else { return }
            AudioDeviceStop(aggregateID, procID)
            gainBox.peakL = 0
            gainBox.peakR = 0
            isSuspended = true
        } else {
            AudioDeviceStart(aggregateID, procID)
            // Volta ao modo normal mesmo se a retomada falhar: sem o IOProc lendo, o app
            // toca no volume original, o que é melhor do que ficar mudo.
            _ = setMuteBehavior(.mutedWhenTapped)
            isSuspended = false
        }
    }

    private func setMuteBehavior(_ behavior: CATapMuteBehavior) -> Bool {
        let previous = muteBehavior
        muteBehavior = behavior
        do {
            try updateProcesses(processObjectIDs)
            return true
        } catch {
            muteBehavior = previous
            return false
        }
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown, let procID = ioProcID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        ioProcID = nil
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    private static func disableInputStreams(
        before firstTapBuffer: Int, total: Int, device: AudioDeviceID, procID: AudioDeviceIOProcID
    ) {
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyIOProcStreamUsage, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr else { return }
        let flagsOffset = MemoryLayout<AudioHardwareIOProcStreamUsage>.offset(of: \.mStreamIsOn) ?? 12
        let byteCount = max(Int(size), flagsOffset + total * MemoryLayout<UInt32>.size)
        let raw = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: 8)
        defer { raw.deallocate() }
        raw.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)
        raw.storeBytes(of: unsafeBitCast(procID, to: UnsafeMutableRawPointer.self), as: UnsafeMutableRawPointer.self)
        size = UInt32(byteCount)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return }
        let count = Int(raw.load(fromByteOffset: MemoryLayout<UnsafeMutableRawPointer>.size, as: UInt32.self))
        let flags = (raw + flagsOffset).assumingMemoryBound(to: UInt32.self)
        for index in 0..<min(count, firstTapBuffer) { flags[index] = 0 }
        AudioObjectSetPropertyData(device, &address, 0, nil, size, raw)
    }

    /// Os streams do tap ficam no fim da entrada do aggregate (depois dos do próprio dispositivo,
    /// ex.: microfone do headset). Devolve o índice do primeiro buffer que pertence ao tap.
    static func firstTapBuffer(inputStreams: [Int], tapChannels: Int) -> Int {
        var first = max(inputStreams.count - 1, 0)
        var accumulated = 0
        for index in inputStreams.indices.reversed() {
            accumulated += inputStreams[index]
            if accumulated >= tapChannels { first = index; break }
        }
        return first
    }

    // MARK: - Render (thread de tempo real: sem alocações, sem locks)

    static func render(
        input: UnsafePointer<AudioBufferList>,
        output: UnsafeMutablePointer<AudioBufferList>,
        gain: GainBox
    ) {
        let fullInput = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outList = UnsafeMutableAudioBufferListPointer(output)
        let firstTap = min(gain.firstTapBuffer, max(fullInput.count - 1, 0))

        var inChannelCount = 0
        if fullInput.count > 0 {
            for index in firstTap..<fullInput.count { inChannelCount += Int(fullInput[index].mNumberChannels) }
        }

        let target = gain.target
        var current = gain.current
        // Rampa suave (~5 ms a 48 kHz) para evitar estalos ao mover o slider.
        let step: Float = 1.0 / 256.0

        guard inChannelCount > 0, fullInput.count > 0, fullInput[firstTap].mData != nil else {
            for buffer in outList { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
            gain.current = target
            return
        }

        let inFirst = fullInput[firstTap]
        let inFrames = Int(inFirst.mDataByteSize) / (MemoryLayout<Float32>.size * max(Int(inFirst.mNumberChannels), 1))
        gain.lastInFrames = inFrames
        if outList.count > 0 {
            gain.lastOutFrames = Int(outList[0].mDataByteSize) / (MemoryLayout<Float32>.size * max(Int(outList[0].mNumberChannels), 1))
        }

        var totalOutChannels = 0
        for outBuffer in outList { totalOutChannels += max(Int(outBuffer.mNumberChannels), 1) }
        // Saída mono (ex.: headset Bluetooth em modo chamada): soma E+D em vez de tocar só o E.
        let monoDownmix = totalOutChannels == 1 && inChannelCount >= 2

        var outChannelBase = 0
        var finalGain = current
        var peakL: Float = 0, peakR: Float = 0
        for outBuffer in outList {
            guard let outData = outBuffer.mData?.assumingMemoryBound(to: Float32.self) else { continue }
            let outChannels = max(Int(outBuffer.mNumberChannels), 1)
            let outFrames = Int(outBuffer.mDataByteSize) / (MemoryLayout<Float32>.size * outChannels)
            let frames = min(inFrames, outFrames)

            var g = current
            for frame in 0..<frames {
                g += (target - g) * step
                for ch in 0..<outChannels {
                    // Mapeia canal de saída → canal de entrada (repete se a saída tiver mais canais).
                    let globalIn = (outChannelBase + ch) % inChannelCount
                    let input = monoDownmix
                        ? (sample(fullInput, from: firstTap, globalChannel: 0, frame: frame)
                            + sample(fullInput, from: firstTap, globalChannel: 1, frame: frame)) * 0.5
                        : sample(fullInput, from: firstTap, globalChannel: globalIn, frame: frame)
                    // Limitador só no boost: abaixo de 100% o sinal passa intacto.
                    let value = g > 1 ? softClip(input * g) : input * g
                    outData[frame * outChannels + ch] = value
                    let global = outChannelBase + ch
                    if global == 0 { peakL = max(peakL, abs(value)) } else if global == 1 { peakR = max(peakR, abs(value)) }
                }
            }
            if frames < outFrames {
                memset(outData + frames * outChannels, 0, (outFrames - frames) * outChannels * MemoryLayout<Float32>.size)
            }
            finalGain = g
            outChannelBase += outChannels
        }
        if monoDownmix { peakR = peakL }
        current = finalGain
        gain.current = current
        gain.peakL = max(peakL, gain.peakL * 0.9)
        gain.peakR = max(peakR, gain.peakR * 0.9)
    }

    /// Limitador suave: até 0,8 passa intacto; acima comprime com tanh e nunca passa de 1,0
    /// (evita a distorção do corte digital quando o boost passa de 100%).
    @inline(__always)
    static func softClip(_ x: Float32) -> Float32 {
        let magnitude = abs(x)
        guard magnitude > 0.8 else { return x }
        return copysign(0.8 + 0.2 * tanh((magnitude - 0.8) / 0.2), x)
    }

    @inline(__always)
    private static func sample(
        _ list: UnsafeMutableAudioBufferListPointer, from firstBuffer: Int, globalChannel: Int, frame: Int
    ) -> Float32 {
        var base = 0
        for index in firstBuffer..<list.count {
            let buffer = list[index]
            let channels = Int(buffer.mNumberChannels)
            if globalChannel < base + channels {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float32.self) else { return 0 }
                let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float32>.size * max(channels, 1))
                guard frame < frames else { return 0 }
                return data[frame * channels + (globalChannel - base)]
            }
            base += channels
        }
        return 0
    }
}

/// Estado do ganho compartilhado com o thread de áudio.
final class GainBox: @unchecked Sendable {
    var target: Float = 1
    var current: Float = 1
    /// Índice do primeiro buffer de entrada que pertence ao tap.
    var firstTapBuffer = 0
    var peakL: Float = 0
    var peakR: Float = 0
    var lastInFrames = 0
    var lastOutFrames = 0
}
