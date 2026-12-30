import SwiftUI
import UIKit
import XCTest

@testable import CrestMobile

@MainActor
final class BrowserLookAndFeelSidebarCropTests: XCTestCase {
    /// The crop once took its sidebar's width from its scale. In a narrow, short
    /// column the sidebar's pins then wrapped and unwrapped in turn, each height
    /// asking for the other's scale, and the layout never returned.
    func testANarrowShortCropFinishesItsLayout() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for height in stride(from: 480.0, through: 600, by: 11) {
            let crop = CGSize(width: BrowserLookAndFeelColumns.previewMinimumWidth, height: height)
            let host = UIHostingController(
                rootView: BrowserLookAndFeelSidebarCrop()
                    .environment(\.browserInteractionCapabilities, BrowserInteractionCapabilities(supportsTouch: true))
                    .frame(width: crop.width, height: crop.height)
            )
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: crop)
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            window.layoutIfNeeded()
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}
