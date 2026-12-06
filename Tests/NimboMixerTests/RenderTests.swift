import CoreAudio
import Testing
@testable import NimboMixer

/// AudioBufferList de teste com dados Float32 intercalados por buffer.
final class TestBufferList {
    let list: UnsafeMutableAudioBufferListPointer
    private var storage: [UnsafeMutablePointer<Float32>] = []

    /// `channels[i]` = canais do buffer i. `fill(buffer, canal, frame)` dá o valor inicial.
    init(channels: [Int], frames: Int, nilData: Set<Int> = [], fill: (Int, Int, Int) -> Float32 = { _, _, _ in 0 }) {
        list = AudioBufferList.allocate(maximumBuffers: channels.count)
        for (index, count) in channels.enumerated() {
            let data = UnsafeMutablePointer<Float32>.allocate(capacity: max(count * frames, 1))
            for frame in 0..<frames { for ch in 0..<count { data[frame * count + ch] = fill(index, ch, frame) } }
            storage.append(data)
            list[index] = AudioBuffer(
                mNumberChannels: UInt32(count),
                mDataByteSize: UInt32(count * frames * MemoryLayout<Float32>.size),
                mData: nilData.contains(index) ? nil : UnsafeMutableRawPointer(data)
            )
        }
    }

    deinit {
        storage.forEach { $0.deallocate() }
        free(list.unsafeMutablePointer)
    }

    func value(buffer: Int, channel: Int, frame: Int) -> Float32 {
        let channels = Int(list[buffer].mNumberChannels)
        return storage[buffer][frame * channels + channel]
    }
}

private func gainBox(_ gain: Float, firstTapBuffer: Int = 0) -> GainBox {
    let box = GainBox()
    box.target = gain
    box.current = gain
    box.firstTapBuffer = firstTapBuffer
    return box
}

private func render(_ input: TestBufferList, _ output: TestBufferList, _ gain: GainBox) {
    ProcessTap.render(input: UnsafePointer(input.list.unsafePointer), output: output.list.unsafeMutablePointer, gain: gain)
}

@Suite("Render: tap → saída com ganho")
struct RenderTests {
    @Test("Estéreo para estéreo em 100% copia sem alterar")
    func passthrough() {
        let input = TestBufferList(channels: [2], frames: 64) { _, ch, f in ch == 0 ? 0.1 + Float(f) / 1000 : -0.2 }
        let output = TestBufferList(channels: [2], frames: 64)
        render(input, output, gainBox(1))
        for f in 0..<64 {
            #expect(output.value(buffer: 0, channel: 0, frame: f) == input.value(buffer: 0, channel: 0, frame: f))
            #expect(output.value(buffer: 0, channel: 1, frame: f) == -0.2)
        }
    }

    @Test("Aplica o ganho", arguments: [0, 0.25, 0.5] as [Float])
    func appliesGain(gain: Float) {
        let input = TestBufferList(channels: [2], frames: 16) { _, _, _ in 0.6 }
        let output = TestBufferList(channels: [2], frames: 16)
        render(input, output, gainBox(gain))
        #expect(abs(output.value(buffer: 0, channel: 0, frame: 10) - 0.6 * gain) < 0.000_1)
    }

    @Test("Saída estéreo em buffers separados (não intercalados)")
    func deinterleavedOutput() {
        let input = TestBufferList(channels: [2], frames: 8) { _, ch, _ in ch == 0 ? 0.3 : -0.4 }
        let output = TestBufferList(channels: [1, 1], frames: 8)
        render(input, output, gainBox(1))
        #expect(output.value(buffer: 0, channel: 0, frame: 3) == 0.3)
        #expect(output.value(buffer: 1, channel: 0, frame: 3) == -0.4)
    }

    @Test("Headset com microfone: ignora o stream do microfone e não troca os canais")
    func skipsHeadsetMic() {
        // Entrada do aggregate: [microfone 1 canal, tap 2 canais].
        let input = TestBufferList(channels: [1, 2], frames: 8) { buffer, ch, _ in
            buffer == 0 ? 0.9 : (ch == 0 ? 0.2 : 0.7)
        }
        let output = TestBufferList(channels: [2], frames: 8)
        render(input, output, gainBox(1, firstTapBuffer: 1))
        #expect(output.value(buffer: 0, channel: 0, frame: 4) == 0.2)
        #expect(output.value(buffer: 0, channel: 1, frame: 4) == 0.7)
    }

    @Test("Saída mono soma E+D em vez de tocar só o esquerdo")
    func monoDownmix() {
        let input = TestBufferList(channels: [2], frames: 8) { _, ch, _ in ch == 0 ? 0 : 0.6 }
        let output = TestBufferList(channels: [1], frames: 8)
        let gain = gainBox(1)
        render(input, output, gain)
        #expect(abs(output.value(buffer: 0, channel: 0, frame: 2) - 0.3) < 0.000_1)
        #expect(gain.peakL == gain.peakR)
    }

    @Test("Saída com 4 canais repete E, D, E, D")
    func repeatsOnWideOutput() {
        let input = TestBufferList(channels: [2], frames: 4) { _, ch, _ in ch == 0 ? 0.1 : 0.2 }
        let output = TestBufferList(channels: [4], frames: 4)
        render(input, output, gainBox(1))
        #expect(output.value(buffer: 0, channel: 0, frame: 1) == 0.1)
        #expect(output.value(buffer: 0, channel: 1, frame: 1) == 0.2)
        #expect(output.value(buffer: 0, channel: 2, frame: 1) == 0.1)
        #expect(output.value(buffer: 0, channel: 3, frame: 1) == 0.2)
    }

    @Test("Tap mono em saída estéreo toca nos dois lados")
    func monoTapToStereo() {
        let input = TestBufferList(channels: [1], frames: 4) { _, _, _ in 0.5 }
        let output = TestBufferList(channels: [2], frames: 4)
        render(input, output, gainBox(1))
        #expect(output.value(buffer: 0, channel: 0, frame: 0) == 0.5)
        #expect(output.value(buffer: 0, channel: 1, frame: 0) == 0.5)
    }

    @Test("Sem entrada: zera a saída e alinha o ganho ao alvo")
    func emptyInput() {
        let input = TestBufferList(channels: [0], frames: 8)
        let output = TestBufferList(channels: [2], frames: 8) { _, _, _ in 0.9 }
        let gain = gainBox(0.5)
        gain.current = 0.1
        render(input, output, gain)
        #expect(output.value(buffer: 0, channel: 0, frame: 7) == 0)
        #expect(gain.current == 0.5)
    }

    @Test("Buffer do tap sem dados: zera a saída")
    func nilInputData() {
        let input = TestBufferList(channels: [2], frames: 8, nilData: [0])
        let output = TestBufferList(channels: [2], frames: 8) { _, _, _ in 0.9 }
        render(input, output, gainBox(1))
        #expect(output.value(buffer: 0, channel: 1, frame: 0) == 0)
    }

    @Test("Entrada menor que a saída: o resto da saída fica em silêncio")
    func shortInput() {
        let input = TestBufferList(channels: [2], frames: 4) { _, _, _ in 0.5 }
        let output = TestBufferList(channels: [2], frames: 8) { _, _, _ in 0.9 }
        render(input, output, gainBox(1))
        #expect(output.value(buffer: 0, channel: 0, frame: 3) == 0.5)
        #expect(output.value(buffer: 0, channel: 0, frame: 4) == 0)
        #expect(output.value(buffer: 0, channel: 1, frame: 7) == 0)
    }

    @Test("Rampa suave: o ganho anda até o alvo sem saltos")
    func gainRamp() {
        let input = TestBufferList(channels: [2], frames: 256) { _, _, _ in 0.5 }
        let output = TestBufferList(channels: [2], frames: 256)
        let gain = gainBox(1)
        gain.current = 0
        render(input, output, gain)
        var previous: Float = 0
        for f in 0..<256 {
            let v = output.value(buffer: 0, channel: 0, frame: f)
            #expect(v >= previous)
            #expect(v - previous < 0.01)
            previous = v
        }
        #expect(gain.current > 0.5 && gain.current < 1)
        // Vários buffers depois chega ao alvo.
        for _ in 0..<20 { render(input, output, gain) }
        #expect(abs(gain.current - 1) < 0.001)
    }

    @Test("Mede o pico de cada lado e decai no silêncio")
    func peaks() {
        let loud = TestBufferList(channels: [2], frames: 16) { _, ch, f in ch == 0 ? (f == 5 ? -0.7 : 0.1) : 0.3 }
        let output = TestBufferList(channels: [2], frames: 16)
        let gain = gainBox(1)
        render(loud, output, gain)
        #expect(abs(gain.peakL - 0.7) < 0.000_1)
        #expect(abs(gain.peakR - 0.3) < 0.000_1)
        let silent = TestBufferList(channels: [2], frames: 16)
        render(silent, output, gain)
        #expect(abs(gain.peakL - 0.63) < 0.000_1)
        #expect(abs(gain.peakR - 0.27) < 0.000_1)
    }

    @Test("Registra a quantidade de frames de entrada e saída")
    func frameCounts() {
        let input = TestBufferList(channels: [2], frames: 12)
        let output = TestBufferList(channels: [2], frames: 20)
        let gain = gainBox(1)
        render(input, output, gain)
        #expect(gain.lastInFrames == 12)
        #expect(gain.lastOutFrames == 20)
    }

    @Test("Abaixo de 100% o limitador não atua: picos altos passam intactos", arguments: [0.9, 1] as [Float])
    func noLimiterBelowUnity(gain: Float) {
        let input = TestBufferList(channels: [2], frames: 8) { _, _, _ in 0.95 }
        let output = TestBufferList(channels: [2], frames: 8)
        render(input, output, gainBox(gain))
        #expect(abs(output.value(buffer: 0, channel: 0, frame: 4) - 0.95 * gain) < 0.000_01)
    }

    @Test("Acima de 100% o limitador atua")
    func limiterAboveUnity() {
        let input = TestBufferList(channels: [2], frames: 8) { _, _, _ in 0.9 }
        let output = TestBufferList(channels: [2], frames: 8)
        render(input, output, gainBox(1.2))
        let y = output.value(buffer: 0, channel: 0, frame: 4)
        #expect(y < 0.9 * 1.2)
        #expect(y == ProcessTap.softClip(0.9 * 1.2))
    }

    @Test("Boost alto nunca passa de 1,0")
    func boostNeverClips() {
        let input = TestBufferList(channels: [2], frames: 8) { _, ch, _ in ch == 0 ? 0.9 : -0.9 }
        let output = TestBufferList(channels: [2], frames: 8)
        render(input, output, gainBox(3))
        #expect(output.value(buffer: 0, channel: 0, frame: 4) <= 1)
        #expect(output.value(buffer: 0, channel: 1, frame: 4) >= -1)
    }
}

@Suite("Limitador suave")
struct SoftClipTests {
    @Test("Até 0,8 passa intacto", arguments: [0, 0.1, -0.5, 0.8, -0.8] as [Float])
    func transparent(x: Float) {
        #expect(ProcessTap.softClip(x) == x)
    }

    @Test("Acima de 0,8 comprime e nunca passa de 1", arguments: [0.81, 1, 1.5, 3, 100] as [Float])
    func compresses(x: Float) {
        let y = ProcessTap.softClip(x)
        #expect(y > 0.8 && y <= 1)
        #expect(y < x)
        #expect(ProcessTap.softClip(-x) == -y)
    }

    @Test("É contínuo e crescente")
    func monotonic() {
        var previous = ProcessTap.softClip(0)
        for i in 1...400 {
            let y = ProcessTap.softClip(Float(i) / 100)
            #expect(y >= previous)
            previous = y
        }
        #expect(abs(ProcessTap.softClip(0.800_01) - 0.8) < 0.001)
    }
}

@Suite("Layout dos streams do aggregate")
struct TapLayoutTests {
    @Test("Encontra o primeiro buffer do tap", arguments: [
        ([2], 2, 0),        // só o tap
        ([1, 2], 2, 1),     // microfone mono + tap
        ([2, 2], 2, 1),     // entrada estéreo do dispositivo + tap
        ([1, 1, 2], 2, 2),  // dois streams do dispositivo + tap
        ([1, 1], 2, 0),     // tap em dois buffers mono
        ([6], 2, 0),        // buffer maior que o tap
        ([], 2, 0),         // sem entrada
    ])
    func firstTapBuffer(streams: [Int], tapChannels: Int, expected: Int) {
        #expect(ProcessTap.firstTapBuffer(inputStreams: streams, tapChannels: tapChannels) == expected)
    }
}
