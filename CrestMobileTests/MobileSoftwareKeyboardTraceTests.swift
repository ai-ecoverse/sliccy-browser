import UIKit
import XCTest

@testable import CrestMobile

final class MobileSoftwareKeyboardTraceTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1210, height: 834)

    func testASliverLeftByRoundingIsATrace() {
        let sliver = CGRect(x: 0, y: screen.maxY - 1.1368683772161603e-13, width: 1210, height: 400)
        XCTAssertTrue(MobileSoftwareKeyboard.leavesTrace(sliver, on: screen))
    }

    func testAKeyboardOffTheScreenLeavesNone() {
        let gone = CGRect(x: 0, y: screen.maxY, width: 1210, height: 400)
        XCTAssertFalse(MobileSoftwareKeyboard.leavesTrace(gone, on: screen))
        XCTAssertFalse(MobileSoftwareKeyboard.leavesTrace(.null, on: screen))
    }

    func testAKeyboardOrItsBarOnTheScreenIsNoTrace() {
        let shown = CGRect(x: 0, y: 434, width: 1210, height: 400)
        let bar = CGRect(x: 0, y: 779, width: 1210, height: 400)
        XCTAssertFalse(MobileSoftwareKeyboard.leavesTrace(shown, on: screen))
        XCTAssertFalse(MobileSoftwareKeyboard.leavesTrace(bar, on: screen))
    }

    func testTheReportThatClearsATraceLeavesNoneItself() {
        let cleared = CGRect(x: 0, y: screen.maxY, width: 1210, height: 0)
        XCTAssertFalse(MobileSoftwareKeyboard.leavesTrace(cleared, on: screen))
    }
}
