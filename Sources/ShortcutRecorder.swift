import AppKit
import Carbon

final class ShortcutRecorder: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private let shortcutLabel: NSTextField
    private let hintLabel: NSTextField
    private let defaultHint = "Use ⌃, ⌥ or ⌘ with a key, or an F-key alone. Esc cancels."
    private let onRecord: (Shortcut) -> String?
    private let onClose: () -> Void
    private var monitor: Any?

    init(current: Shortcut, onRecord: @escaping (Shortcut) -> String?, onClose: @escaping () -> Void) {
        self.onRecord = onRecord
        self.onClose = onClose

        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 150),
                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = "Mic Mutter Shortcut"
        panel.isReleasedWhenClosed = false
        panel.level = .floating

        let titleLabel = NSTextField(labelWithString: "Press the new shortcut")
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)

        shortcutLabel = NSTextField(labelWithString: current.displayString)
        shortcutLabel.font = .systemFont(ofSize: 26, weight: .medium)

        hintLabel = NSTextField(wrappingLabelWithString: defaultHint)
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.alignment = .center

        let stack = NSStackView(views: [titleLabel, shortcutLabel, hintLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        panel.contentView = stack

        super.init()
        panel.delegate = self
    }

    func show() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            self?.handle(event)
            return nil
        }
        panel.center()
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        panel.makeKeyAndOrderFront(nil)
    }

    private func handle(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(Shortcut.supportedModifiers)
        if event.type == .flagsChanged {
            shortcutLabel.stringValue = modifiers.isEmpty ? "…" : Shortcut.symbols(for: modifiers)
            return
        }
        if Int(event.keyCode) == kVK_Escape && modifiers.isEmpty {
            panel.close()
            return
        }
        guard let shortcut = Shortcut(event: event) else {
            showError(defaultHint)
            return
        }
        shortcutLabel.stringValue = shortcut.displayString
        if let error = onRecord(shortcut) {
            showError(error)
        } else {
            panel.close()
        }
    }

    private func showError(_ message: String) {
        hintLabel.stringValue = message
        hintLabel.textColor = .systemRed
        NSSound.beep()
    }

    func windowWillClose(_ notification: Notification) {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        onClose()
    }
}
