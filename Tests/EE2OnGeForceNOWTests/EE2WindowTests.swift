import AppKit
import ImageIO
import WebKit
import XCTest
import PoECore
@testable import EE2OnGeForceNOW

final class EE2WindowTests: XCTestCase {
    /// Opt in with EE2 running in English. Exercises its real browser client over loopback.
    @MainActor
    func testFloatingWindow() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["POE_EE2_LIVE"] == "1")
        _ = NSApplication.shared
        _ = try XCTUnwrap(EE2Window.client, "Launch Exiled Exchange 2 first")
        let screen = try XCTUnwrap(NSScreen.main)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..")
        let data = try GameData(directory: root.appendingPathComponent("Data"))
        let formatter = ItemTextFormatter(data: data, style: .advanced)
        let panel = EE2Window()
        defer { panel.dismiss() }
        let clipboard = NSPasteboard.general.changeCount
        var active = true
        for (name, category) in [("rare_ring", "Ring"), ("inv_rare_gloves", "Gloves")] {
            let url = root.appendingPathComponent("Fixtures/screens/\(name).jpg")
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            async let ready: Void = panel.prepare()
            let text = try await Task.detached {
                try formatter.read(image: image, cursor: nil)
            }.value
            try await ready
            let item = try XCTUnwrap(text)
            try await panel.present(item, on: screen, cursor: .zero, whileActive: { active })
            let web = try XCTUnwrap(panel.contentView as? WKWebView)
            let content = try await web.evaluateJavaScript("document.getElementById('price-window').innerText")
            XCTAssertTrue((content as? String)?.contains("Category: \(category)") == true)
            XCTAssertTrue(panel.isVisible)
            XCTAssertTrue(panel.collectionBehavior.contains(.fullScreenAuxiliary))
            XCTAssertGreaterThan(panel.level.rawValue, Int(CGShieldingWindowLevel()))
            XCTAssertEqual(NSPasteboard.general.changeCount, clipboard)
        }
        // Moving the mouse alone must not close a locked check. Leaving the stream must.
        try await Task.sleep(for: .milliseconds(750))
        XCTAssertTrue(panel.isVisible)
        active = false
        try await Task.sleep(for: .milliseconds(850))
        XCTAssertFalse(panel.isVisible)
        XCTAssertNil(panel.contentView)
    }
}
