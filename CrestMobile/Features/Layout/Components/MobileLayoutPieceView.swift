import SwiftUI

// MARK: - Types

/// Where a piece of a wide window's layout is drawn: in a row down a side, in
/// a bar, in a rail of icons, on a line of its own down a side, in the
/// system's column, or as a row of a bar's More menu.
enum MobileLayoutPieceForm {
    case row
    case bar
    case rail
    case line
    case column
    case menu

    // MARK: - Variables

    /// Whether the system draws the piece from its label.
    var isSystemDrawn: Bool { self == .column || self == .menu }

    /// The largest text the piece shows. A row and a rail keep their size, as
    /// a system toolbar does; a line down a side grows with its text.
    var largestText: DynamicTypeSize { self == .line || isSystemDrawn ? .accessibility5 : .xLarge }
}

/// One piece of a wide window's layout, drawn for the place it stands in.
struct MobileLayoutPieceView: View {
    // MARK: - Static Variables

    /// The least the address field and a strip of tabs take beside the rest
    /// of their row, which they otherwise fill.
    private static let leastAddress: CGFloat = 120
    private static let leastStrip: CGFloat = 100

    // MARK: - Variables

    let piece: LayoutPiece
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    var body: some View {
        drawing
            .modifier(MobileLayoutPieceSize(sizing: context.sizing(of: piece), form: form))
            .dynamicTypeSize(...form.largestText)
            .environment(\.browserInteractionCapabilities, context.capabilities)
            // Only the pieces in the system's column are its items; the rest
            // draw themselves beside it too.
            .environment(\.mobileBrowserControlPlacement, form == .column ? controlPlacement : .chrome)
    }

    // MARK: - Actions - Drawing

    @ViewBuilder private var drawing: some View {
        if piece.isGroup {
            MobileLayoutButtonGroup(piece: piece, form: form, context: context)
        } else {
            single
        }
    }

    @ViewBuilder private var single: some View {
        switch MobileLayoutPieceRole(piece) {
        case .address: address
        case .pins: pins
        case .tabs: tabs
        case .spaces: spaces
        case .spacesButton: spacesButton
        case .nowPlaying: MobileLayoutNowPlaying(piece: piece, form: form, context: context)
        case .room: room
        case .historyStep: MobileLayoutHistoryButton(command: piece.command, form: form, context: context)
        case .reload: MobileLayoutReloadButton(form: form, context: context)
        case .siteControls: MobileLayoutSiteControlsButton(form: form, context: context)
        case .library: MobileLayoutLibraryButton(form: form, context: context)
        case .newTab: MobileLayoutNewTabButton(form: form, context: context)
        case .command: command
        case .absent: EmptyView()
        }
    }

    /// The address field, or a button for it where only a button fits.
    @ViewBuilder private var address: some View {
        switch form {
        case .row, .bar:
            field.frame(minWidth: Self.leastAddress, maxWidth: .infinity)
        case .line:
            field
        case .rail, .column, .menu:
            MobileLayoutButton(command: .openLocation, symbol: name.symbol, form: form, context: context)
        }
    }

    private var field: some View {
        MobileLayoutAddress(piece: piece, context: context)
    }

    @ViewBuilder private var pins: some View {
        switch form {
        case .row, .bar, .rail, .column:
            MobileLayoutPinRun(piece: piece, isDown: form == .rail, name: name, context: context)
        case .line: MobileLayoutPinTiles(piece: piece, context: context)
        case .menu: MobileLayoutPinsMenu(name: name, context: context)
        }
    }

    /// The Space's open tabs. Down a wide side they are the sidebar's own
    /// list, which the page of each Space draws.
    @ViewBuilder private var tabs: some View {
        switch form {
        case .row, .bar: MobileLayoutTabStrip(context: context).frame(minWidth: Self.leastStrip, maxWidth: .infinity)
        case .rail: MobileLayoutRailTabs(context: context)
        case .line, .column, .menu: EmptyView()
        }
    }

    @ViewBuilder private var spaces: some View {
        switch form {
        case .row, .bar, .line:
            MobileLayoutSpaces(isLine: form == .line, fillsRow: form == .row, name: name, context: context)
        case .rail, .column, .menu: spacesButton
        }
    }

    private var spacesButton: some View {
        MobileLayoutSpacesMenu(name: name, endsWithLayout: form != .menu, context: context)
            .modifier(MobileLayoutButtonLook(form: form))
            .modifier(MobileLayoutRunGlass())
    }

    /// Room that pushes what stands on either side of it apart. Down a side it
    /// is only a gap.
    @ViewBuilder private var room: some View {
        switch form {
        case .row, .bar: Color.clear.frame(minWidth: 0, maxWidth: .infinity).accessibilityHidden(true)
        case .rail, .line: Color.clear.frame(height: CrestSpacing.medium).accessibilityHidden(true)
        case .column, .menu: EmptyView()
        }
    }

    @ViewBuilder private var command: some View {
        if let command = piece.command {
            MobileLayoutButton(command: command, form: form, context: context)
        }
    }

    // MARK: - Actions - Reading

    /// What the layout calls the piece.
    private var name: MobileLayoutPieceSummary { MobileLayoutPieceSummary(piece) }
}
