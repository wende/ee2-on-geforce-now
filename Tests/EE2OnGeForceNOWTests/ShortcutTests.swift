import AppKit
import Carbon.HIToolbox
import XCTest
@testable import EE2OnGeForceNOW

final class ShortcutTests: XCTestCase {
    /// Ask WindowServer where the listener actually registered. No keys are posted.
    @MainActor
    func testAnnotatedSessionTap() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["POE_INPUT_LIVE"] == "1")
        for active in AXIsProcessTrusted() ? [false, true] : [false] {
            let tap = try XCTUnwrap(KeyTap(active: active) { _ in false }, "Check Input Monitoring for the test runner")
            try withExtendedLifetime(tap) {
                var count: UInt32 = 0
                XCTAssertEqual(CGGetEventTapList(0, nil, &count), .success)
                var taps = Array(repeating: CGEventTapInformation(), count: Int(count))
                XCTAssertEqual(CGGetEventTapList(count, &taps, &count), .success)
                let info = try XCTUnwrap(taps.first {
                    $0.tappingProcess == getpid() && $0.enabled &&
                    $0.options == (active ? .defaultTap : .listenOnly) &&
                    $0.eventsOfInterest & (1 << CGEventType.keyDown.rawValue) != 0
                })
                XCTAssertEqual(info.tapPoint, .cgAnnotatedSessionEventTap)
                XCTAssertNotEqual(info.eventsOfInterest & (1 << CGEventType.keyUp.rawValue), 0)
            }
        }
    }

    func testOnlyExactShortcutsMatch() {
        XCTAssertEqual(Shortcut(keyCode: kVK_ANSI_D, flags: .maskControl), .check)
        XCTAssertEqual(Shortcut(keyCode: kVK_ANSI_C, flags: .maskControl), .copy)
        XCTAssertEqual(Shortcut(keyCode: kVK_Escape, flags: []), .dismiss)
        XCTAssertNil(Shortcut(keyCode: kVK_ANSI_D, flags: [.maskControl, .maskShift]))
        XCTAssertNil(Shortcut(keyCode: kVK_ANSI_C, flags: .maskCommand))
        XCTAssertNil(Shortcut(keyCode: kVK_ANSI_D, flags: []))
        XCTAssertNil(Shortcut(keyCode: kVK_Escape, flags: .maskAlternate))
    }

    func testOnlyThePoE2StreamIsEligible() {
        XCTAssertTrue(GameSession.isGameTitle("Path of Exile 2 on GeForce NOW"))
        XCTAssertTrue(GameSession.isGameTitle("Path of Exile II on GeForce NOW – Safari"))
        XCTAssertFalse(GameSession.isGameTitle("GeForce NOW"))
        XCTAssertFalse(GameSession.isGameTitle("Path of Exile on GeForce NOW"))
        XCTAssertFalse(GameSession.isGameTitle("Window"))
        XCTAssertFalse(GameSession.isGameTitle("Path of Exile 2 – Trade"))
    }
}
