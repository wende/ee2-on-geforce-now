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

    var imageCursor: CGPoint {
        let frame = screen.frame, scale = screen.backingScaleFactor
        return CGPoint(x: (cursor.x - frame.minX) * scale, y: (frame.maxY - cursor.y) * scale)
    }
}

/// System Settings can show an old grant after a rebuild. A successful preflight
/// must not overwrite an actual ScreenCaptureKit refusal.
enum CaptureStatus {
    case needsPermission, untested, working, denied, failed

    var blocked: Bool { self == .needsPermission || self == .denied }

    mutating func preflight(_ allowed: Bool) {
        if !allowed { self = .needsPermission }
        else if self == .needsPermission { self = .untested }
    }

    mutating func recordFailure(_ error: Error) {
        guard !(error is CancellationError) else { return }
        let ns = error as NSError
        self = ns.domain == SCStreamErrorDomain && ns.code == SCStreamError.Code.userDeclined.rawValue
            ? .denied : .failed
    }
}

/// The menu test and both shortcuts use the same capture path. Only an explicit
/// request takes a frame. Stash tooltips can be far from the cursor.
@MainActor
final class ScreenCapture {
    var onChange: (() -> Void)?
    private(set) var status: CaptureStatus = .untested {
        didSet { if oldValue != status { onChange?() } }
    }

    func refresh() { status.preflight(CGPreflightScreenCaptureAccess()) }

    func image(on screen: NSScreen, whileActive: () -> Bool) async throws -> CGImage {
        do {
            let image = try await snapshot(on: screen, whileActive: whileActive)
            try Task.checkCancellation()
            status = .working
            return image
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { throw CancellationError() }
            status.recordFailure(error)
            if status == .denied {
                throw NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue,
                              userInfo: [NSLocalizedDescriptionKey: "Screen Recording blocked. Check the $ menu."])
            }
            throw error
        }
    }

    private func snapshot(on screen: NSScreen, whileActive: () -> Bool) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        guard whileActive() else { throw CancellationError() }
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let display = content.displays.first(where: { $0.displayID == id }) else {
            throw NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.noDisplayList.rawValue)
        }
        let me = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.width = Int(screen.frame.width * screen.backingScaleFactor)
        config.height = Int(screen.frame.height * screen.backingScaleFactor)
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
