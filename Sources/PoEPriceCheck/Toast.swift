import AppKit

/// Small "Copied …" bubble by the cursor that fades out on its own. Like the result panel, it floats above a
/// fullscreen game and never takes keyboard focus.
@MainActor
final class Toast {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 36),
                        styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false

        let box = NSVisualEffectView()
        box.material = .hudWindow
        box.state = .active
        box.blendingMode = .behindWindow
        box.wantsLayer = true
        box.layer?.cornerRadius = 10
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        panel.contentView = box
    }

    private(set) var inProgress = false

    func dismissProgress() {
        guard inProgress else { return }
        inProgress = false
        panel.orderOut(nil)
    }

    /// A progress message is silent and stays visible until replaced or dismissed.
    func show(_ text: String, ok: Bool? = nil) {
        hideWork?.cancel()
        inProgress = ok == nil
        label.stringValue = (ok.map { $0 ? "✓ " : "✕ " } ?? "") + text
        label.textColor = ok == false ? NSColor(red: 1, green: 0.55, blue: 0.5, alpha: 1) : .white
        let width = min(520, label.intrinsicContentSize.width + 28)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        var origin = CGPoint(x: mouse.x + 18, y: mouse.y - 52)
        if let f = screen?.visibleFrame {
            origin.x = min(max(origin.x, f.minX + 8), f.maxX - width - 8)
            origin.y = min(max(origin.y, f.minY + 8), f.maxY - 44)
        }
        panel.setFrame(NSRect(origin: origin, size: CGSize(width: width, height: 36)), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        guard let ok else { return }
        NSSound(named: ok ? "Pop" : "Basso")?.play()

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.3
                self.panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    if self?.panel.alphaValue == 0 { self?.panel.orderOut(nil) }
                }
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 1.4 : 2.5), execute: work)
    }
}
