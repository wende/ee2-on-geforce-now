import ScreenCaptureKit
import XCTest
@testable import EE2OnGeForceNOW

final class CaptureStatusTests: XCTestCase {
    func testPreflightDoesNotClaimAVerifiedFrame() {
        var status = CaptureStatus.working
        status.preflight(false)
        XCTAssertTrue(status.blocked)
        status.preflight(true)
        XCTAssertEqual(status, .untested)
        XCTAssertFalse(status.blocked)
    }

    func testLiveDenialSurvivesOptimisticPreflight() {
        var status = CaptureStatus.working
        status.recordFailure(NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue))
        XCTAssertTrue(status.blocked)
        status.preflight(true)
        XCTAssertEqual(status, .denied)
        status.recordFailure(CancellationError())
        XCTAssertEqual(status, .denied)
    }

    func testSessionLossAndUnrelatedErrorsAreNotPermissionDenials() {
        var status = CaptureStatus.working
        status.recordFailure(CancellationError())
        XCTAssertEqual(status, .working)
        status.recordFailure(NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.internalError.rawValue))
        XCTAssertEqual(status, .failed)
        XCTAssertFalse(status.blocked)
        status.recordFailure(NSError(domain: NSCocoaErrorDomain, code: SCStreamError.Code.userDeclined.rawValue))
        XCTAssertFalse(status.blocked)
    }
}
