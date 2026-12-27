import CoreGraphics

extension TouchWindowPlacement {
    // MARK: - Static Variables

    /// The room the window's own buttons take in its corner, at the size they
    /// open to under a finger or a pointer.
    static let windowButtons = LayoutFrame(x: 0, y: 0, width: 115, height: 44)

    // MARK: - Actions - Reading

    /// Whether the side with the open tabs has the address field in it, so the
    /// field comes out with a hidden sidebar.
    var sidebarHoldsAddress: Bool {
        guard let sidebar, !sidebar.isRail else { return false }
        return sidebar.parts.pieces.contains { $0.kind == .addressField }
    }

    /// Whether the button of `command` stands in a bar or on the side without
    /// the open tabs, which stay when the sidebar hides.
    func keepsInView(_ command: BrowserCommand) -> Bool {
        let rows = (top?.rows ?? []) + (bottom?.rows ?? [])
        return (rows.flatMap(\.shown) + (otherSide?.parts.pieces ?? [])).contains { $0.command == command }
    }
}

extension LayoutEdgeParts {
    /// The pieces down a side, from its first line to its last.
    var pieces: [LayoutPiece] { (head + body + foot).flatMap(\.pieces) }
}
