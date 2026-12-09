import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let muter = MicMuter()
    private let hotKey = HotKey()
    private var shortcut = Shortcut.load()
    private var hotKeyRegistered = false
    private var recorder: ShortcutRecorder?
    private let hud = HUD()
    private var lastNotMuted = Set<String>()
    private let holdThreshold: TimeInterval = 0.4
    private var pressStart: Date?
    private var holdIndicator: DispatchWorkItem?
    private var iconMonitor: Any?
    private let pushToTalkKey = "PushToTalk"

    private var pushToTalk: Bool {
        get { UserDefaults.standard.object(forKey: pushToTalkKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: pushToTalkKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        iconMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
            guard let self, let button = self.statusItem.button, event.window == button.window,
                  !event.modifierFlags.contains(.control) else { return event }
            if event.type == .leftMouseDown {
                button.highlight(true)
                self.pressBegan()
            } else {
                button.highlight(false)
                self.pressEnded()
            }
            return nil
        }

        muter.onChange = { [weak self] in self?.muterChanged() }
        muter.start()

        hotKey.onPress = { [weak self] in self?.pressBegan() }
        hotKey.onRelease = { [weak self] in self?.pressEnded() }
        hotKeyRegistered = hotKey.register(shortcut)

        updateIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if muter.isMuted {
            muter.setMuted(false)
            muter.waitUntilApplied()
        }
    }

    private enum State {
        case on, muted, partiallyMuted
    }

    private var state: State {
        guard muter.isMuted else { return .on }
        return muter.notMutedDevices.isEmpty ? .muted : .partiallyMuted
    }

    private var stillOnText: String {
        "Still on: " + muter.notMutedDevices.joined(separator: ", ")
    }

    private func muterChanged() {
        let current = Set(muter.notMutedDevices)
        if !current.subtracting(lastNotMuted).isEmpty {
            showHUD()
        }
        lastNotMuted = current
        updateIcon()
    }

    private func pressBegan() {
        pressStart = Date()
        toggleMute()
        guard pushToTalk else { return }
        let indicator = DispatchWorkItem { [weak self] in self?.showHoldHUD() }
        holdIndicator = indicator
        DispatchQueue.main.asyncAfter(deadline: .now() + holdThreshold, execute: indicator)
    }

    private func pressEnded() {
        holdIndicator?.cancel()
        holdIndicator = nil
        guard let start = pressStart else { return }
        pressStart = nil
        if pushToTalk && Date().timeIntervalSince(start) >= holdThreshold {
            toggleMute()
        }
    }

    private func showHoldHUD() {
        switch state {
        case .on:
            hud.show(symbol: "mic.fill", tint: .systemGreen, title: "Talking", sticky: true)
        case .muted:
            hud.show(symbol: "mic.slash.fill", tint: .systemRed, title: "Muted While Held", sticky: true)
        case .partiallyMuted:
            hud.show(symbol: "exclamationmark.triangle.fill", tint: .systemOrange, title: "Not Fully Muted", detail: stillOnText, sticky: true)
        }
    }

    private func showHUD() {
        switch state {
        case .on:
            hud.show(symbol: "mic.fill", tint: .labelColor, title: "Microphone On")
        case .muted:
            hud.show(symbol: "mic.slash.fill", tint: .systemRed, title: "Microphone Muted")
        case .partiallyMuted:
            hud.show(symbol: "exclamationmark.triangle.fill", tint: .systemOrange, title: "Not Fully Muted", detail: stillOnText)
        }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let symbol: String
        let tint: NSColor?
        let description: String
        switch state {
        case .on:
            (symbol, tint, description) = ("mic", nil, "Microphone on")
        case .muted:
            (symbol, tint, description) = ("mic.slash.fill", .systemRed, "Microphone muted")
        case .partiallyMuted:
            (symbol, tint, description) = ("exclamationmark.triangle.fill", .systemOrange, "Not fully muted. \(stillOnText)")
        }
        var image = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
        if let tint {
            image = image?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [tint]))
            image?.isTemplate = false
        } else {
            image?.isTemplate = true
        }
        button.image = image
        button.toolTip = "\(description) (\(shortcut.displayString))"
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        statusItem.menu = buildMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        menu.addItem(item(muter.isMuted ? "Unmute Microphone" : "Mute Microphone", #selector(toggleMute)))
        for name in muter.isMuted ? muter.notMutedDevices : [] {
            let warning = NSMenuItem(title: "⚠︎ Can't mute: \(name)", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)
        }
        menu.addItem(.separator())

        let shortcutInfo = NSMenuItem(title: "Shortcut: \(shortcut.displayString)", action: nil, keyEquivalent: "")
        shortcutInfo.isEnabled = false
        menu.addItem(shortcutInfo)
        if !hotKeyRegistered {
            let warning = NSMenuItem(title: "Shortcut is taken by another app", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)
        }
        menu.addItem(item("Change Shortcut…", #selector(changeShortcut)))
        menu.addItem(.separator())

        let talk = item("Push-to-Talk (hold shortcut or icon)", #selector(togglePushToTalk))
        talk.state = pushToTalk ? .on : .off
        menu.addItem(talk)
        let login = item("Launch at Login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())

        menu.addItem(item("Quit Mic Mutter", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
        return menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    @objc private func toggleMute() {
        muter.toggle()
        showHUD()
    }

    @objc private func changeShortcut() {
        guard recorder == nil else { return }
        hotKey.unregister()
        let recorder = ShortcutRecorder(current: shortcut, onRecord: { [weak self] candidate in
            guard let self else { return nil }
            guard self.hotKey.register(candidate) else {
                return "\(candidate.displayString) is taken by another app. Try another."
            }
            self.shortcut = candidate
            self.shortcut.save()
            self.hotKeyRegistered = true
            self.updateIcon()
            return nil
        }, onClose: { [weak self] in
            guard let self else { return }
            self.hotKeyRegistered = self.hotKey.register(self.shortcut)
            self.recorder = nil
        })
        self.recorder = recorder
        recorder.show()
    }

    @objc private func togglePushToTalk() {
        pushToTalk.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
