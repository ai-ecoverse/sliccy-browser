import SwiftUI
import XCTest

@testable import CrestMobile

final class MobileSettledWindowSizeTests: XCTestCase {
    private let wide = CGSize(width: 1210, height: 782)
    private let narrow = CGSize(width: 375, height: 711)

    func testAWindowWithNoSizeYetIsNotTakenForANarrowOne() {
        var settled = MobileSettledWindowSize()
        XCTAssertFalse(settled.settle(at: .zero, isResizing: false, scenePhase: .active))
        XCTAssertEqual(settled.presentation(isPhone: false), .regular)
        XCTAssertEqual(settled.presentation(isPhone: true), .compact)
    }

    func testAWindowThatStartsWhileResizingTakesItsFirstSize() {
        var settled = MobileSettledWindowSize()
        XCTAssertTrue(settled.settle(at: wide, isResizing: true, scenePhase: .active))
        XCTAssertEqual(settled.size, wide)
    }

    func testAnEmptySizeKeepsTheLastOne() {
        var settled = MobileSettledWindowSize()
        _ = settled.settle(at: wide, isResizing: false, scenePhase: .active)
        XCTAssertFalse(settled.settle(at: .zero, isResizing: false, scenePhase: .active))
        XCTAssertEqual(settled.size, wide)
    }

    func testADragHoldsTheSizeUntilItEnds() {
        var settled = MobileSettledWindowSize()
        _ = settled.settle(at: wide, isResizing: false, scenePhase: .active)
        XCTAssertFalse(settled.settle(at: narrow, isResizing: true, scenePhase: .active))
        XCTAssertTrue(settled.settle(at: narrow, isResizing: false, scenePhase: .active))
        XCTAssertEqual(settled.size, narrow)
    }

    func testASizeFromTheBackgroundWaitsForTheWindowToComeBack() {
        var settled = MobileSettledWindowSize()
        _ = settled.settle(at: wide, isResizing: false, scenePhase: .active)
        XCTAssertFalse(settled.settle(at: narrow, isResizing: false, scenePhase: .background))
        XCTAssertEqual(settled.size, wide)
        XCTAssertTrue(settled.settle(at: narrow, isResizing: true, scenePhase: .inactive))
        XCTAssertEqual(settled.size, narrow)
    }

    func testAPictureOfANarrowWindowTakenWhileAwayLeavesTheWideLayoutOnReturn() {
        var settled = MobileSettledWindowSize()
        _ = settled.settle(at: wide, isResizing: false, scenePhase: .active)
        _ = settled.settle(at: narrow, isResizing: false, scenePhase: .background)
        _ = settled.settle(at: wide, isResizing: true, scenePhase: .inactive)
        XCTAssertEqual(settled.presentation(isPhone: false), .regular)
        _ = settled.settle(at: wide, isResizing: true, scenePhase: .active)
        XCTAssertEqual(settled.presentation(isPhone: false), .regular)
    }
}
