import CoreAudio
import Foundation

final class MicMuter {
    var onChange: (() -> Void)?
    private(set) var isMuted: Bool
    private(set) var notMutedDevices: [String] = []

    private let defaults = UserDefaults.standard
    private let mutedKey = "Muted"
    private let savedKey = "SavedInputLevels"
    private var observedDevices = Set<AudioObjectID>()
    private var started = false

    init() {
        isMuted = defaults.bool(forKey: mutedKey)
    }

    private var savedLevels: [String: [String: Double]] {
        get { defaults.dictionary(forKey: savedKey) as? [String: [String: Double]] ?? [:] }
        set { defaults.set(newValue, forKey: savedKey) }
    }

    func start() {
        guard !started else { return }
        started = true
        var address = AudioDevices.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioDevices.system, &address, .main) { [weak self] _, _ in
            self?.devicesChanged()
        }
        devicesChanged()
    }

    func toggle() {
        setMuted(!isMuted)
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        defaults.set(muted, forKey: mutedKey)
        apply()
    }

    private func devicesChanged() {
        for device in AudioDevices.microphones() where !observedDevices.contains(device) {
            observe(device)
        }
        apply()
    }

    private func apply() {
        for device in AudioDevices.microphones() {
            if isMuted {
                mute(device)
            } else {
                restore(device)
            }
        }
        refreshStatus()
    }

    private func refreshStatus() {
        notMutedDevices = isMuted
            ? AudioDevices.microphones().filter { !AudioDevices.isSilenced($0) }.map { AudioDevices.name($0) ?? "Unknown microphone" }
            : []
        onChange?()
    }

    private func observe(_ device: AudioObjectID) {
        observedDevices.insert(device)
        for control in InputControl.allCases {
            var address = AudioDevices.address(control.selector, kAudioObjectPropertyScopeInput, kAudioObjectPropertyElementWildcard)
            AudioObjectAddPropertyListenerBlock(device, &address, .main) { [weak self] _, _ in
                guard let self, self.isMuted else { return }
                self.mute(device)
                self.refreshStatus()
            }
        }
    }

    private func mute(_ device: AudioObjectID) {
        guard let uid = AudioDevices.uid(device) else { return }
        var control = InputControl.mute
        var elements = AudioDevices.settableElements(device, .mute)
        if elements.isEmpty {
            control = .volume
            elements = AudioDevices.settableElements(device, .volume)
        }
        guard !elements.isEmpty else { return }

        var saved = savedLevels[uid] ?? [:]
        for element in elements {
            guard let current = AudioDevices.read(device, control, element) else { continue }
            let key = "\(control.rawValue).\(element)"
            if current != control.mutedValue {
                saved[key] = Double(current)
                AudioDevices.write(device, control, element, control.mutedValue)
            } else if saved[key] == nil {
                saved[key] = Double(current)
            }
        }
        savedLevels[uid] = saved
    }

    private func restore(_ device: AudioObjectID) {
        guard let uid = AudioDevices.uid(device), let saved = savedLevels[uid] else { return }
        for (key, value) in saved {
            let parts = key.split(separator: ".")
            guard parts.count == 2,
                  let control = InputControl(rawValue: String(parts[0])),
                  let element = AudioObjectPropertyElement(parts[1]) else { continue }
            AudioDevices.write(device, control, element, Float(value))
        }
        savedLevels[uid] = nil
    }
}
