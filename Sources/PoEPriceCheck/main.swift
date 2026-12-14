import AppKit
import PoECore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var check: ItemCheck!
    private var tap: KeyTap?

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
        statusItem.button?.image = NSImage(systemSymbolName: "dollarsign.circle", accessibilityDescription: "EE2 OCR")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        if !KeyTap.permitted { KeyTap.requestPermission() }
        installTap()
        Task.detached(priority: .utility) { TooltipReader.warmUp() }
    }

    private func installTap() {
        tap = KeyTap { [weak self] in self?.check.handle($0) ?? false }
        if tap?.active != true {
            Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self else { timer.invalidate(); return }
                    if (self.tap == nil && KeyTap.permitted) || (self.tap != nil && AXIsProcessTrusted()) {
                        self.tap = KeyTap { [weak self] in self?.check.handle($0) ?? false }
                    }
                    if self.tap?.active == true { timer.invalidate() }
                }
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "⌃D   Check price in EE2", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "⌃C   Copy item text", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        if EE2Window.client == nil {
            menu.addItem(withTitle: "Open Exiled Exchange 2", action: #selector(openEE2), keyEquivalent: "").target = self
        }
        if !CGPreflightScreenCaptureAccess() { addPermission(menu, "Screen Recording", "ScreenCapture") }
        if tap == nil { addPermission(menu, "Input Monitoring", "ListenEvent") }
        if tap?.active == false { addPermission(menu, "Accessibility to keep ⌃D out of the game", "Accessibility") }
        menu.addItem(withTitle: "Quit PoEPriceCheck", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
    }

    private func addPermission(_ menu: NSMenu, _ label: String, _ pane: String) {
        let item = menu.addItem(withTitle: "Allow \(label)…", action: #selector(openSettings), keyEquivalent: "")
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
