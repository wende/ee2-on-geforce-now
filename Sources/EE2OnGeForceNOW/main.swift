import AppKit
import PoECore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let name = "EE2 on GeForce NOW"
    private var statusItem: NSStatusItem!
    private var check: ItemCheck!
    private var tap: KeyTap?
    private var lastShortcut: (key: Shortcut, time: Date)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            check = try ItemCheck(data: GameData(directory: Bundle.main.resourceURL!))
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't load the PoE 2 OCR dictionary"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "dollarsign.circle", accessibilityDescription: name)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        if !KeyTap.permitted { KeyTap.requestPermission() }
        check.capture.onChange = { [weak self] in self?.updateIcon() }
        check.capture.refresh()
        refreshTap()
        if tap?.active != true {
            Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    self?.refreshTap()
                    if self == nil || self?.tap?.active == true { timer.invalidate() }
                }
            }
        }
        Task.detached(priority: .utility) { TooltipReader.warmUp() }
    }

    private func refreshTap() {
        let trusted = AXIsProcessTrusted()
        if tap?.isEnabled != true || (tap?.active == true && !trusted) { tap = nil }
        if tap?.active == trusted { return }
        let receive: @MainActor (Shortcut) -> Bool = { [weak self] key in
            guard let self else { return false }
            if key != .dismiss { self.lastShortcut = (key, .now) }
            return self.check.handle(key)
        }
        // A stale Accessibility grant must not prevent listen-only operation.
        if trusted, let active = KeyTap(active: true, handle: receive) { tap = active }
        if tap == nil, KeyTap.permitted { tap = KeyTap(active: false, handle: receive) }
        updateIcon()
    }

    private func updateIcon() {
        let status = check.capture.status
        let warning = tap?.isEnabled != true || status.blocked || status == .failed
        statusItem.button?.imagePosition = warning ? .imageLeading : .imageOnly
        statusItem.button?.title = warning ? "!" : ""
        statusItem.button?.toolTip = warning ? "\(name) needs attention" : name
    }

    @objc private func testRecording() {
        guard let screen = NSScreen.main else { return }
        Task {
            let alert = NSAlert()
            do {
                _ = try await check.capture.image(on: screen) { true }
                alert.messageText = "Screen Recording works"
                alert.informativeText = "Captured one frame and discarded it."
            } catch {
                alert.messageText = check.capture.status.blocked ? "Screen Recording blocked" : "Screen capture failed"
                alert.informativeText = check.capture.status.blocked
                    ? "Re-enable Screen Recording for \(name) in System Settings, then quit and reopen the app."
                    : error.localizedDescription
            }
            alert.runModal()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshTap()
        check.capture.refresh()
        menu.removeAllItems()
        menu.addItem(withTitle: "⌃D   Check price in EE2", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "⌃C   Copy item text", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        if tap?.isEnabled == true {
            let received = lastShortcut.map {
                "Received \($0.key == .check ? "⌃D" : "⌃C") at \($0.time.formatted(date: .omitted, time: .standard))"
            } ?? "No shortcut received yet"
            menu.addItem(withTitle: "Listening · \(received)", action: nil, keyEquivalent: "")
        } else {
            addPermission(menu, "Shortcuts unavailable · Check Input Monitoring", "ListenEvent")
        }
        switch check.capture.status {
        case .needsPermission, .denied:
            addPermission(menu, "Screen Recording blocked · Open Settings", "ScreenCapture")
        case .untested:
            menu.addItem(withTitle: "Screen Recording allowed · Untested", action: nil, keyEquivalent: "")
        case .working:
            menu.addItem(withTitle: "Screen Recording verified", action: nil, keyEquivalent: "")
        case .failed:
            menu.addItem(withTitle: "Last screen capture failed", action: nil, keyEquivalent: "")
        }
        menu.addItem(withTitle: "Test Screen Recording…", action: #selector(testRecording), keyEquivalent: "").target = self
        if tap?.active == false { addPermission(menu, "Allow Accessibility to keep ⌃D out of the game", "Accessibility") }
        menu.addItem(.separator())
        if EE2Window.client == nil {
            menu.addItem(withTitle: "Open Exiled Exchange 2", action: #selector(openEE2), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Quit \(name)", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
    }

    private func addPermission(_ menu: NSMenu, _ label: String, _ pane: String) {
        let item = menu.addItem(withTitle: "\(label)…", action: #selector(openSettings), keyEquivalent: "")
        item.target = self
        item.representedObject = pane
    }

    @objc private func openSettings(_ item: NSMenuItem) {
        guard let pane = item.representedObject as? String,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func openEE2() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: EE2Window.bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } else {
            let alert = NSAlert()
            alert.messageText = "Install Exiled Exchange 2 in Applications first."
            alert.runModal()
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
