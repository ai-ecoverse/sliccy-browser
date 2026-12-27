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

    /// The buttons visionOS's toolbar holds after those a person put there. It
    /// is the one place that stays whatever the window shows, so the sidebar's
    /// button is there unless a bar or the other side has it, and Settings,
    /// which opens the layout's editor, unless the layout has it anywhere.
    var ornamentKeeps: [BrowserCommand] {
        let inColumn = ((column?.upper ?? []) + (column?.lower ?? [])).flatMap(\.buttonCommands)
        var kept: [BrowserCommand] = []
        if sidebar != nil, !inColumn.contains(.toggleSidebar), !keepsInView(.toggleSidebar) {
            kept.append(.toggleSidebar)
        }
        let inSidebar = (sidebar?.parts.pieces ?? []).flatMap(\.buttonCommands)
        if !(inColumn + inSidebar).contains(.openSettings), !keepsInView(.openSettings) { kept.append(.openSettings) }
        return kept
    }
}

extension LayoutEdgeParts {
    /// The pieces down a side, from its first line to its last.
    var pieces: [LayoutPiece] { (head + body + foot).flatMap(\.pieces) }
}
