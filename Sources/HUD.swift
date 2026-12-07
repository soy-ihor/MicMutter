import AppKit

final class HUD {
    private let panel: NSPanel
    private let imageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(wrappingLabelWithString: "")
    private var generation = 0

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 200),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let radius: CGFloat = 22
        let mask = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = mask

        imageView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 60, weight: .regular)

        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.alignment = .center

        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .labelColor
        detailLabel.alignment = .center
        detailLabel.preferredMaxLayoutWidth = 180

        let stack = NSStackView(views: [imageView, titleLabel, detailLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(stack)

        NSLayoutConstraint.activate([
            background.widthAnchor.constraint(equalToConstant: 220),
            background.heightAnchor.constraint(greaterThanOrEqualToConstant: 200),
            stack.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: background.topAnchor, constant: 26),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: background.leadingAnchor, constant: 20),
        ])
        panel.contentView = background
    }

    func show(symbol: String, tint: NSColor, title: String, detail: String? = nil, sticky: Bool = false) {
        imageView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        imageView.contentTintColor = tint
        titleLabel.stringValue = title
        detailLabel.stringValue = detail ?? ""
        detailLabel.isHidden = detail == nil

        guard let content = panel.contentView, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 120)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)

        generation += 1
        let current = generation
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        guard !sticky else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + (detail == nil ? 1.2 : 4)) { [weak self] in
            guard let self, self.generation == current else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.35
                self.panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self, self.generation == current else { return }
                self.panel.orderOut(nil)
            })
        }
    }
}
