import Carbon.HIToolbox
import XCTest
@testable import PoEPriceCheck

final class ShortcutTests: XCTestCase {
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
