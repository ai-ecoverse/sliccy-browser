import Foundation
import UIKit

/// The layouts a kind of device keeps, as its settings name them, and what of
/// its bar a person can choose there.
struct MobileDeviceLayouts: Sendable {
    // MARK: - Types

    /// One layout: the bar's of a narrow window, or a wide window's own.
    struct Layout: Sendable {
        let name: LocalizedStringResource
        var isWide = false
        /// What brings up a window as wide as it is for, where this one isn't.
        var way: LocalizedStringResource?
    }

    // MARK: - Static Variables

    /// What a folding phone's layouts are called. "Open" alone is a button's
    /// word in the string catalog, so other languages need these apart from it.
    private static let closedName = LocalizedStringResource(
        "Folding iPhone, closed", defaultValue: "Closed", comment: "Names the layout of a folding iPhone while closed")
    private static let openName = LocalizedStringResource(
        "Folding iPhone, open", defaultValue: "Open", comment: "Names the layout of a folding iPhone while open")

    static let phone = MobileDeviceLayouts(
        layouts: [Layout(name: "Toolbar")], barTitle: "Bar", hidesBarWhileScrolling: true)

    /// A folding phone while it is closed.
    static let closedPhone = MobileDeviceLayouts(
        layouts: [
            Layout(name: closedName),
            Layout(name: openName, isWide: true, way: "Open iPhone to customize it"),
        ], barTitle: "Bar", hidesBarWhileScrolling: true)

    /// The same phone open, where Crest can still have a narrow window beside
    /// another app.
    static let openPhone = MobileDeviceLayouts(
        layouts: [
            Layout(name: closedName, way: "Close iPhone to customize it"),
            Layout(name: openName, isWide: true, way: "Make the window wide to customize it"),
        ], barTitle: "Bar", hidesBarWhileScrolling: true)

    /// An iPad has a bar in its narrow windows only, and never hides it.
    static let pad = MobileDeviceLayouts(
        layouts: [
            Layout(name: "Wide windows", isWide: true, way: "Make the window wide to customize it"),
            Layout(name: "Narrow windows", way: "Make the window narrow to customize it"),
        ], barTitle: "Bar in narrow windows", hidesBarWhileScrolling: false)

    /// A window on Apple Vision Pro never gets narrow enough for a bar.
    static let vision = MobileDeviceLayouts(
        layouts: [Layout(name: "Window", isWide: true)], barTitle: "Bar", hidesBarWhileScrolling: false, hasBar: false)

    // MARK: - Variables

    /// In the order Settings shows them, at most one for each kind of window.
    let layouts: [Layout]
    /// What the choice of the bar's edge is called.
    let barTitle: LocalizedStringResource
    /// Whether the bar can leave while a page scrolls.
    let hidesBarWhileScrolling: Bool
    /// Whether any window of the device has the bar.
    var hasBar = true

    // MARK: - Actions - Lookup

    /// The layouts of this device, which knows by `isOnClosedDisplay` whether
    /// a phone that folds is closed.
    @MainActor
    static func current(isOnClosedDisplay: Bool) -> MobileDeviceLayouts {
        #if os(visionOS)
            return vision
        #else
            return fitting(isOnClosedDisplay: isOnClosedDisplay)
        #endif
    }

    @MainActor
    private static func fitting(isOnClosedDisplay: Bool) -> MobileDeviceLayouts {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return pad }
        guard MobileFoldingDevice.shared.folds else { return phone }
        return isOnClosedDisplay ? closedPhone : openPhone
    }
}
