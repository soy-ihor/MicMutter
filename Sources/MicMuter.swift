import CoreAudio
import Foundation

final class MicMuter {
    var onChange: (() -> Void)?
    private(set) var isMuted: Bool
    private(set) var notMutedDevices: [String] = []

    private let defaults = UserDefaults.standard
    private let mutedKey = "Muted"
    private let savedKey = "SavedInputLevels"
    private let queue = DispatchQueue(label: "io.github.soy-ihor.MicMutter.audio")

    private var targetMuted: Bool
    private var observedDevices = Set<AudioObjectID>()
    private var unresponsiveDevices = Set<AudioObjectID>()
    private var started = false

    init() {
        isMuted = defaults.bool(forKey: mutedKey)
        targetMuted = isMuted
    }

    private var savedLevels: [String: [String: Double]] {
        get { defaults.dictionary(forKey: savedKey) as? [String: [String: Double]] ?? [:] }
        set { defaults.set(newValue, forKey: savedKey) }
    }

    func start() {
        queue.async { [self] in
            guard !started else { return }
            started = true
            var address = AudioDevices.address(kAudioHardwarePropertyDevices)
            AudioObjectAddPropertyListenerBlock(AudioDevices.system, &address, queue) { [weak self] _, _ in
                self?.devicesChanged()
            }
            devicesChanged()
        }
    }

    func toggle() {
        setMuted(!isMuted)
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        defaults.set(muted, forKey: mutedKey)
        queue.async { [self] in
            targetMuted = muted
            apply()
        }
    }

    func waitUntilApplied() {
        queue.sync {}
    }

    private func devicesChanged() {
        let devices = AudioDevices.microphones()
        unresponsiveDevices.formIntersection(devices)
        for device in devices where !observedDevices.contains(device) {
            observe(device)
        }
        apply()
    }

    private func apply() {
        let devices = AudioDevices.microphones()
        if targetMuted {
            mute(devices)
        } else {
            devices.forEach(restore)
        }
        refreshStatus()
    }

    private func refreshStatus() {
        let names = targetMuted
            ? AudioDevices.microphones().filter { !AudioDevices.isSilenced($0) }.map { AudioDevices.name($0) ?? "Unknown microphone" }
            : []
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notMutedDevices = names
            self.onChange?()
        }
    }

    private func observe(_ device: AudioObjectID) {
        observedDevices.insert(device)
        for control in InputControl.allCases {
            var address = AudioDevices.address(control.selector, kAudioObjectPropertyScopeInput, kAudioObjectPropertyElementWildcard)
            AudioObjectAddPropertyListenerBlock(device, &address, queue) { [weak self] _, _ in
                guard let self, self.targetMuted else { return }
                self.mute([device])
                self.refreshStatus()
            }
        }
    }

    private struct PendingWrite {
        let device: AudioObjectID
        let control: InputControl
        let element: AudioObjectPropertyElement
    }

    private func mute(_ devices: [AudioObjectID]) {
        var levels = savedLevels
        var writes: [PendingWrite] = []
        for device in devices {
            guard !unresponsiveDevices.contains(device), let uid = AudioDevices.uid(device) else { continue }
            var control = InputControl.mute
            var elements = AudioDevices.settableElements(device, .mute)
            if elements.isEmpty {
                control = .volume
                elements = AudioDevices.settableElements(device, .volume)
            }
            guard !elements.isEmpty else { continue }

            var saved = levels[uid] ?? [:]
            for element in elements {
                guard let current = AudioDevices.read(device, control, element) else { continue }
                let key = "\(control.rawValue).\(element)"
                if current != control.mutedValue {
                    saved[key] = Double(current)
                    writes.append(PendingWrite(device: device, control: control, element: element))
                } else if saved[key] == nil {
                    saved[key] = Double(current)
                }
            }
            levels[uid] = saved
        }
        savedLevels = levels
        guard !writes.isEmpty else { return }

        let lock = NSLock()
        var failed = Set<AudioObjectID>()
        DispatchQueue.concurrentPerform(iterations: writes.count) { index in
            let write = writes[index]
            guard !AudioDevices.write(write.device, write.control, write.element, write.control.mutedValue) else { return }
            lock.lock()
            failed.insert(write.device)
            lock.unlock()
        }
        unresponsiveDevices.formUnion(failed)
    }

    private func restore(_ device: AudioObjectID) {
        guard !unresponsiveDevices.contains(device), let uid = AudioDevices.uid(device), let saved = savedLevels[uid] else { return }
        for (key, value) in saved {
            let parts = key.split(separator: ".")
            guard parts.count == 2,
                  let control = InputControl(rawValue: String(parts[0])),
                  let element = AudioObjectPropertyElement(parts[1]),
                  AudioDevices.read(device, control, element) != Float(value) else { continue }
            AudioDevices.write(device, control, element, Float(value))
        }
        savedLevels[uid] = nil
    }
}
