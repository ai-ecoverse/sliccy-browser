import SwiftUI

/// The buttons an address field holds at its two ends, in order, as its
/// layout places them. One that keeps its room stands at the field's edge;
/// one that shows on hover comes out just inside those while the pointer is
/// over the field or something it opened is in use. At the end it floats over
/// the address, as a tab's close button floats over its title. At the start
/// the address moves over for it, so the site it names stays in view. The
/// field's owner draws each one, and says when one is out.
@MainActor
struct BrowserAddressHeldButtons {
    // MARK: - Types

    /// One button the field holds, where it stands.
    struct Button: Identifiable {
        /// The layout's button this one draws.
        let held: LayoutHeldButton
        /// Whether it comes out while the pointer is over the field rather
        /// than keeping its room at the edge.
        let showsOnHover: Bool
        /// Whether one that shows on hover is out now.
        var isOut = false

        var id: UUID { held.id }
    }

    // MARK: - Static Variables

    /// A field that holds no buttons of the layout's.
    static var none: Self { Self(leading: [], trailing: []) }

    // MARK: - Variables

    /// The buttons at the field's start, before its lock, from the edge in.
    var leading: [Button]
    /// The buttons at the field's end, after its address, from the address
    /// out.
    var trailing: [Button]

    /// The buttons at the start that keep their room.
    var leadingKept: [Button] { leading.filter { !$0.showsOnHover } }
    /// The buttons at the end that keep their room.
    var trailingKept: [Button] { trailing.filter { !$0.showsOnHover } }
    /// The buttons at the start that came out on hover, the address moved over
    /// for them.
    var leadingFloating: [Button] { leading.filter { $0.showsOnHover && $0.isOut } }
    /// The buttons at the end that came out on hover, floating over the
    /// address.
    var trailingFloating: [Button] { trailing.filter { $0.showsOnHover && $0.isOut } }

    // MARK: - Actions - Measuring

    /// How wide `buttons` stand side by side, `spacing` apart.
    static func width(of buttons: [Button], spacing: CGFloat) -> CGFloat {
        guard !buttons.isEmpty else { return 0 }
        let size = BrowserSidebarAddressFieldMetrics.securityControlSize
        return CGFloat(buttons.count) * size + CGFloat(buttons.count - 1) * spacing
    }
}
