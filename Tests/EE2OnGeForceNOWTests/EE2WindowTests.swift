import AppKit
import ImageIO
import WebKit
import XCTest
import PoECore
@testable import EE2OnGeForceNOW

final class EE2WindowTests: XCTestCase {
    /// Opt in with EE2 running. Loads its real browser client without a window and drops
    /// the save message, so EE2's config stays unchanged.
    @MainActor
    func testClientSavesSettingsAndListsPermanentLeaguesFirst() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["POE_EE2_LIVE"] == "1")
        let pid = try XCTUnwrap(EE2Window.client?.processIdentifier, "Launch Exiled Exchange 2 first")
        let config = EE2Window.configuration()
        config.userContentController.addUserScript(WKUserScript(source: """
            window.savedSettings = [];
            const send = WebSocket.prototype.send;
            WebSocket.prototype.send = function (data) {
                const event = JSON.parse(data);
                if (event.name !== 'CLIENT->MAIN::save-config') return send.call(this, data);
                window.savedSettings.push(JSON.parse(event.payload.contents));
            };
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 460, height: 800), configuration: config)
        web.load(URLRequest(url: try EE2Window.localClient(pid: pid)))
        let deadline = ContinuousClock.now + .seconds(15)
        var ready = false
        while !ready, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
            ready = try await web.evaluateJavaScript(
                "!!document.querySelector('#overlay-window textarea[placeholder][rows=\"1\"]')") as? Bool == true
        }
        XCTAssertTrue(ready, "EE2's browser client didn't load")
        let result = try await web.callAsyncJavaScript("""
            const response = await fetch('/proxy/www.pathofexile.com/api/trade2/data/leagues');
            const leagues = (await response.json()).result.map(league => league.id);
            const before = window.savedSettings.length;
            \(EE2Window.saveSettings)
            return [leagues.slice(0, 2).join(), before, window.savedSettings.length,
                    typeof window.savedSettings[0]?.leagueId];
            """, arguments: [:], contentWorld: .page) as? [Any]
        XCTAssertEqual(result?[0] as? String, "Standard,Hardcore")
        // EE2 doesn't save on its own while the page keeps focus.
        XCTAssertEqual((result?[1] as? NSNumber)?.intValue, 0)
        XCTAssertEqual((result?[2] as? NSNumber)?.intValue, 1)
        XCTAssertEqual(result?[3] as? String, "string")
    }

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
