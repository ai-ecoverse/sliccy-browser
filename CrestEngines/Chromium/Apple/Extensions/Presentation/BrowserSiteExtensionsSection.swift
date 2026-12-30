import SwiftUI

/// The page's extension tiles in Site Controls: every extension that acts on
/// the page, in rows that grow as more do, in the order the person left
/// them. A tile dragged a few points lifts out of the grid and follows the
/// pointer, the others making room where it would land, and letting it go
/// keeps that order. A Chrome Web Store page adds a tile that installs its
/// extension.
struct BrowserSiteExtensionsSection: View {
    // MARK: - Types

    /// A tile the person is dragging: its extension, where the pointer holds
    /// it, from its middle, and the place the core lands it in, in the grid's
    /// own space.
    private struct Lift: Equatable {
        let id: String
        let grab: CGSize
        var location: CGPoint
        var index: Int
    }

    // MARK: - Static Variables

    /// How far a pointer moves before a tile lifts, so a sloppy click still
    /// runs it.
    private static let liftDistance: CGFloat = 4

    // MARK: - Variables

    /// The core that says where a dragged tile would land.
    let core: CrestCore?
    let actions: [BrowserExtensionActionPresentation]
    let perform: (BrowserExtensionActionPresentation, BrowserExtensionPopupAnchor?) -> Void
    let togglePinned: (BrowserExtensionActionPresentation) -> Void
    var presentMenu:
        (BrowserExtensionActionPresentation, BrowserExtensionPopupAnchor?) ->
            Void = { _, _ in }
    /// Installs the extension a Chrome Web Store page shows, or nil elsewhere.
    var install: (() -> Void)?
    /// Keeps the extensions in the order given, first to last.
    let arrange: ([String]) -> Void

    @Environment(\.siteControlsMetrics) private var metrics
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var lift: Lift?
    @State private var gridSize = CGSize.zero
    @State private var click = BrowserDragClick()
    /// Whether a drag is under way, which falls back when it ends or is cut
    /// off; one cut off drops its tile where it came from.
    @GestureState private var isDragging = false

    private var columns: Int { BrowserSiteControlMetrics.extensionColumnCount }

    var body: some View {
        if !actions.isEmpty || install != nil {
            let shown = shownActions
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: metrics.tileSpacing), count: columns),
                spacing: metrics.tileSpacing
            ) {
                ForEach(shown) { action in
                    if action.id == lift?.id { gap } else { tile(action) }
                }
                if let install {
                    installTile(install)
                }
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { gridSize = $0 }
            .simultaneousGesture(
                DragGesture(minimumDistance: Self.liftDistance, coordinateSpace: .local)
                    .updating($isDragging) { _, isDragging, _ in isDragging = true }
                    .onChanged { moved(start: $0.startLocation, location: $0.location) }
                    .onEnded { _ in land() }
            )
            .onChange(of: isDragging) { _, isDragging in
                // A drag that ended lands first; only one cut off still
                // holds its tile a turn later, and only it goes back.
                guard !isDragging, let id = lift?.id else { return }
                Task { @MainActor in
                    await Task.yield()
                    if lift?.id == id { lift = nil }
                }
            }
            .overlay(alignment: .topLeading) {
                if let lift, let action = actions.first(where: { $0.id == lift.id }) {
                    preview(action, lift: lift)
                }
            }
            .animation(CrestMotion.dragSource.unlessReducingMotion(reduceMotion), value: shown.map(\.id))
        }
    }

    // MARK: - Actions - Order

    /// The tiles as they show now: a lifted one out of its place and into
    /// the one it would land in.
    private var shownActions: [BrowserExtensionActionPresentation] {
        guard let lift, let from = actions.firstIndex(where: { $0.id == lift.id }) else { return actions }
        var shown = actions
        let action = shown.remove(at: from)
        shown.insert(action, at: min(lift.index, shown.count))
        return shown
    }

    /// Lifts the tile under `start` once the pointer moves, then carries it
    /// to `location`, into the place the core lands it in.
    private func moved(start: CGPoint, location: CGPoint) {
        let places = places
        if var lifted = lift {
            lifted.location = location
            let grid = StripScene(
                .siteExtensions, slots: places, readsRightToLeft: layoutDirection == .rightToLeft)
            let aim = core.flatMap {
                grid.aim(
                    lifted: actions.firstIndex { $0.id == lifted.id }, at: location, holding: lifted.grab,
                    previous: lifted.index, by: $0)
            }
            lifted.index = aim?.index ?? lifted.index
            lift = lifted
            return
        }
        guard actions.count > 1, gridSize.width > 0,
            let index = places.firstIndex(where: { reach(of: $0).contains(start) })
        else { return }
        let place = places[index]
        lift = Lift(
            id: actions[index].id, grab: CGSize(width: start.x - place.midX, height: start.y - place.midY),
            location: location, index: index)
    }

    /// Lets the lifted tile go where it shows, keeping the order when it
    /// moved.
    private func land() {
        guard lift != nil else { return }
        let order = shownActions.map(\.id)
        lift = nil
        click.ignore()
        click.released()
        if order != actions.map(\.id) { arrange(order) }
    }

    /// Moves a tile one place along, as VoiceOver's Move Left and Move Right
    /// do.
    private func move(_ action: BrowserExtensionActionPresentation, by offset: Int) {
        var order = actions.map(\.id)
        guard let from = order.firstIndex(of: action.id), order.indices.contains(from + offset) else { return }
        order.swapAt(from, from + offset)
        arrange(order)
    }

    // MARK: - Actions - Geometry

    private var tileWidth: CGFloat {
        max((gridSize.width - metrics.tileSpacing * CGFloat(columns - 1)) / CGFloat(columns), 0)
    }

    /// Where the page's extensions stand, along the rows, counted from the
    /// left as the pointer is.
    private var places: [CGRect] {
        actions.indices.map { place in
            CGRect(
                x: CGFloat(place % columns) * (tileWidth + metrics.tileSpacing),
                y: CGFloat(place / columns) * (metrics.extensionTileHeight + metrics.tileSpacing),
                width: tileWidth, height: metrics.extensionTileHeight
            ).mirrored(in: gridSize.width, reading: layoutDirection)
        }
    }

    /// Where a press takes hold of the tile at `place`: on it, or in the gap
    /// after it or under it.
    private func reach(of place: CGRect) -> CGRect {
        CGRect(
            x: layoutDirection == .rightToLeft ? place.minX - metrics.tileSpacing : place.minX, y: place.minY,
            width: place.width + metrics.tileSpacing, height: place.height + metrics.tileSpacing)
    }

    // MARK: - Actions - Drawing

    private func tile(_ action: BrowserExtensionActionPresentation) -> some View {
        BrowserSiteExtensionActionButton(
            action: action,
            perform: { anchor in
                guard lift == nil, !click.isIgnored else { return }
                perform(action, anchor)
            },
            togglePinned: { togglePinned(action) },
            presentMenu: { presentMenu(action, $0) },
            move: { move(action, by: $0) }
        )
    }

    /// The place a lifted tile would land in.
    private var gap: some View {
        RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous)
            .fill(CrestColor.quietChromeSurface)
            .frame(maxWidth: .infinity)
            .frame(height: metrics.extensionTileHeight)
            .accessibilityHidden(true)
    }

    /// A lifted tile, under the pointer where it holds it, over the grid.
    private func preview(_ action: BrowserExtensionActionPresentation, lift: Lift) -> some View {
        BrowserSiteExtensionActionLabel(action: action)
            .frame(width: tileWidth)
            .siteControlsCard()
            .background(CrestColor.windowBackground, in: .rect(cornerRadius: metrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous)
                    .strokeBorder(CrestColor.subtleBorder, lineWidth: 1)
            }
            .crestElevation(.lifted)
            .scaleEffect(1.05)
            .environment(\.layoutDirection, layoutDirection)
            .position(x: lift.location.x - lift.grab.width, y: lift.location.y - lift.grab.height)
            // The pointer counts from the left in every language.
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func installTile(_ install: @escaping () -> Void) -> some View {
        Button(action: install) {
            Image(systemName: "plus.app")
                .font(.system(size: BrowserSiteControlMetrics.extensionGlyphSize - 3, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: metrics.extensionTileHeight)
                .contentShape(.rect)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: metrics.cardRadius))
        .siteControlsCard()
        .accessibilityLabel(Text("Install Extension…"))
        .accessibilityIdentifier("site-control-install-extension")
        .help(Text("Install Extension…"))
    }
}
