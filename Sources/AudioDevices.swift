import CoreAudio
import Foundation

enum InputControl: String, CaseIterable {
    case mute
    case volume

    var selector: AudioObjectPropertySelector {
        self == .mute ? kAudioDevicePropertyMute : kAudioDevicePropertyVolumeScalar
    }

    var mutedValue: Float {
        self == .mute ? 1 : 0
    }
}

enum AudioDevices {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func allDevices() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func microphones() -> [AudioObjectID] {
        allDevices().filter { inputChannelCount($0) > 0 && isPhysical($0) }
    }

    static func isPhysical(_ device: AudioObjectID) -> Bool {
        var address = address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport) == noErr else { return true }
        return transport != kAudioDeviceTransportTypeVirtual
            && transport != kAudioDeviceTransportTypeAggregate
            && transport != kAudioDeviceTransportTypeAutoAggregate
    }

    static func inputChannelCount(_ device: AudioObjectID) -> UInt32 {
        var address = address(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return buffers.reduce(0) { $0 + $1.mNumberChannels }
    }

    static func uid(_ device: AudioObjectID) -> String? {
        stringProperty(device, kAudioDevicePropertyDeviceUID)
    }

    static func name(_ device: AudioObjectID) -> String? {
        stringProperty(device, kAudioObjectPropertyName)
    }

    private static func stringProperty(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func settableElements(_ device: AudioObjectID, _ control: InputControl) -> [AudioObjectPropertyElement] {
        let channels = inputChannelCount(device)
        let candidates = [kAudioObjectPropertyElementMain] + (channels > 0 ? Array(1...channels) : [])
        return candidates.filter { element in
            var address = address(control.selector, kAudioObjectPropertyScopeInput, element)
            guard AudioObjectHasProperty(device, &address) else { return false }
            var settable: DarwinBoolean = false
            return AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
        }
    }

    static func isSilenced(_ device: AudioObjectID) -> Bool {
        let muteElements = settableElements(device, .mute)
        if !muteElements.isEmpty, muteElements.allSatisfy({ read(device, .mute, $0) == InputControl.mute.mutedValue }) {
            return true
        }
        let volumeElements = settableElements(device, .volume)
        return !volumeElements.isEmpty && volumeElements.allSatisfy { read(device, .volume, $0) == InputControl.volume.mutedValue }
    }

    static func read(_ device: AudioObjectID, _ control: InputControl, _ element: AudioObjectPropertyElement) -> Float? {
        var address = address(control.selector, kAudioObjectPropertyScopeInput, element)
        switch control {
        case .mute:
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
            return Float(value)
        case .volume:
            var value: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
            return value
        }
    }

    @discardableResult
    static func write(_ device: AudioObjectID, _ control: InputControl, _ element: AudioObjectPropertyElement, _ newValue: Float) -> Bool {
        var address = address(control.selector, kAudioObjectPropertyScopeInput, element)
        switch control {
        case .mute:
            var value: UInt32 = newValue != 0 ? 1 : 0
            return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
        case .volume:
            var value = Float32(newValue)
            return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
        }
    }
}
