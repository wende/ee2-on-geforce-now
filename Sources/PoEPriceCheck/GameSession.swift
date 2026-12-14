import AppKit
import ScreenCaptureKit

/// Pin the check to the frontmost stream, display and mouse position at key-down.
/// The GeForce NOW launcher can outlive the stream in the same process.
@MainActor
struct GameSession {
    private let app: NSRunningApplication
    private let window: CGWindowID
    let screen: NSScreen
    let cursor: CGPoint

    nonisolated static func isGameTitle(_ title: String) -> Bool {
        let name = title.lowercased()
        return name.contains("geforce now") && (name.contains("path of exile 2") || name.contains("path of exile ii"))
    }

    init?() {
        let mouse = NSEvent.mouseLocation
        guard let app = NSWorkspace.shared.frontmostApplication,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]],
              let game = windows.first(where: {
                  ($0[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier &&
                  ($0[kCGWindowLayer as String] as? Int) == 0 &&
                  Self.isGameTitle($0[kCGWindowName as String] as? String ?? "")
              }), let id = game[kCGWindowNumber as String] as? CGWindowID else { return nil }
        self.app = app
        self.window = id
        self.screen = screen
        self.cursor = mouse
    }

    var isActive: Bool {
        guard app.isActive,
              let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, window) as? [[String: Any]],
              let current = windows.first, current[kCGWindowIsOnscreen as String] as? Bool == true,
              let title = current[kCGWindowName as String] as? String else { return false }
        return Self.isGameTitle(title)
    }

    /// Keep the full display since stash tooltips can be drawn far from the cursor.
    func capture() async throws -> (image: CGImage, cursor: CGPoint) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let display = content.displays.first(where: { $0.displayID == id }),
              isActive else { throw CancellationError() }
        let me = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
        let config = SCStreamConfiguration()
        let frame = screen.frame, scale = screen.backingScaleFactor
        config.width = Int(frame.width * scale)
        config.height = Int(frame.height * scale)
        config.showsCursor = false
        config.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return (image, CGPoint(x: (cursor.x - frame.minX) * scale, y: (frame.maxY - cursor.y) * scale))
    }
}
