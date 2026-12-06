import CoreAudio
import Foundation

struct CoreAudioError: Error, CustomStringConvertible {
    let status: OSStatus
    let context: String

    var description: String {
        let code = UInt32(bitPattern: status)
        let bytes = [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }
        let fourCC = bytes.allSatisfy { $0 >= 32 && $0 < 127 }
            ? "'\(String(bytes: bytes, encoding: .ascii) ?? "")'"
            : "\(status)"
        return "\(context) falhou (\(fourCC))"
    }
}

@inline(__always)
func check(_ status: OSStatus, _ context: @autoclosure () -> String) throws {
    guard status == noErr else { throw CoreAudioError(status: status, context: context()) }
}

extension AudioObjectPropertyAddress {
    init(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) {
        self.init(mSelector: selector, mScope: scope, mElement: element)
    }
}

extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    func hasProperty(_ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        return AudioObjectHasProperty(self, &address)
    }

    func isPropertySettable(_ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        var settable: DarwinBoolean = false
        let status = AudioObjectIsPropertySettable(self, &address, &settable)
        return status == noErr && settable.boolValue
    }

    /// Lê uma propriedade de tamanho fixo (UInt32, Float32, pid_t, AudioObjectID...).
    func read<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, default value: T) throws -> T {
        var address = address
        var result = value
        var size = UInt32(MemoryLayout<T>.size)
        try check(
            AudioObjectGetPropertyData(self, &address, 0, nil, &size, &result),
            "Leitura da propriedade \(address.mSelector) do objeto \(self)"
        )
        return result
    }

    /// Lê uma propriedade que é um array de valores de tamanho fixo.
    func readArray<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, of _: T.Type) throws -> [T] {
        var address = address
        var size: UInt32 = 0
        try check(
            AudioObjectGetPropertyDataSize(self, &address, 0, nil, &size),
            "Tamanho da propriedade \(address.mSelector)"
        )
        let count = Int(size) / MemoryLayout<T>.stride
        guard count > 0 else { return [] }
        let buffer = UnsafeMutablePointer<T>.allocate(capacity: count)
        defer { buffer.deallocate() }
        try check(
            AudioObjectGetPropertyData(self, &address, 0, nil, &size, buffer),
            "Leitura da propriedade \(address.mSelector)"
        )
        return Array(UnsafeBufferPointer(start: buffer, count: Int(size) / MemoryLayout<T>.stride))
    }

    /// Lê uma propriedade CFString.
    func readString(_ address: AudioObjectPropertyAddress) throws -> String {
        var address = address
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        try check(
            withUnsafeMutablePointer(to: &value) {
                AudioObjectGetPropertyData(self, &address, 0, nil, &size, $0)
            },
            "Leitura da string \(address.mSelector)"
        )
        return (value?.takeRetainedValue() as String?) ?? ""
    }

    func write<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, value: T) throws {
        var address = address
        var value = value
        try check(
            AudioObjectSetPropertyData(self, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value),
            "Escrita da propriedade \(address.mSelector)"
        )
    }
}

// MARK: - Dispositivos

enum AudioDevices {
    static func defaultOutputDevice() throws -> AudioDeviceID {
        try AudioObjectID.system.read(
            AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice),
            default: AudioDeviceID(kAudioObjectUnknown)
        )
    }

    static func uid(of device: AudioDeviceID) throws -> String {
        try device.readString(AudioObjectPropertyAddress(kAudioDevicePropertyDeviceUID))
    }

    static func name(of device: AudioDeviceID) -> String {
        (try? device.readString(AudioObjectPropertyAddress(kAudioObjectPropertyName))) ?? "Saída"
    }

    /// Saídas que podem ser escolhidas como padrão.
    static func outputDevices() -> [OutputDeviceInfo] {
        let ids = (try? AudioObjectID.system.readArray(
            AudioObjectPropertyAddress(kAudioHardwarePropertyDevices), of: AudioDeviceID.self
        )) ?? []
        let canBeDefault = AudioObjectPropertyAddress(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioDevicePropertyScopeOutput)
        return OutputDeviceInfo.selectable(ids.map { id in
            OutputDeviceInfo.Candidate(
                id: id,
                name: name(of: id),
                uid: try? uid(of: id),
                outputChannels: streamChannels(of: id, scope: kAudioObjectPropertyScopeOutput).reduce(0, +),
                canBeDefault: ((try? id.read(canBeDefault, default: UInt32(0))) ?? 0) != 0
            )
        })
    }

    /// Número de canais de cada stream (buffer) do dispositivo no escopo dado.
    static func streamChannels(of device: AudioDeviceID, scope: AudioObjectPropertyScope) -> [Int] {
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyStreamConfiguration, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return [] }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.map { Int($0.mNumberChannels) }
    }
}
