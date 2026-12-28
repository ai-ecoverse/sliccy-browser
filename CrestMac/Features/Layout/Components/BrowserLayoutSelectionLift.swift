import SwiftUI

/// The window's layout selection over everything the window shows, while it
/// glides from one tile or chip to another: over the bars, the sides and the
/// page it passes. Inside a piece that holds tiles or chips, the piece draws
/// it under their icons and titles instead. It follows the tab the window
/// shows, and takes no press.
struct BrowserLayoutSelectionLift: View {
    // MARK: - Variables

    let model: BrowserRootModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the window shows now.
    private var shown: BrowserLayoutSelection.Shown {
        let spaceID = model.browser.shownSpace?.id
        return .init(spaceID: spaceID, tabID: spaceID.flatMap { model.browser.windowModel?.shownTabID(in: $0) })
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let selection = model.layoutSelection
        let glide = selection.glide
        Color.clear
            .overlay {
                if glide.pose != nil {
                    BrowserSidebarSelectionGlideSlice(glide: glide)
                        .mask { outside(selection.rooms) }
                        .modifier(SpaceColorScheme(space: model.browser.shownSpace))
                        // It is whole from its first frame, as the pieces'
                        // slices are, rather than fading in as it moves.
                        .transition(.identity)
                        // It sets off once each piece has drawn it where
                        // it leaves.
                        .onAppear { depart(glide) }
                        .onChange(of: glide.departures) { depart(glide) }
                }
            }
            .onChange(of: shown) { previous, current in
                let animates = BrowserDeviceAppearanceStore.shared.animatesTabSelection
                selection.follow(
                    from: previous, to: current,
                    animation: animates ? CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion) : nil)
            }
            .onDisappear { glide.land() }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Everything but `rooms`, each where it stands in the window.
    private func outside(_ rooms: [ObjectIdentifier: CGRect]) -> some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            rooms.values.reduce(Path(CGRect(origin: .zero, size: frame.size))) { shape, room in
                shape.subtracting(Path(room.offsetBy(dx: -frame.minX, dy: -frame.minY)))
            }
            .fill()
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func depart(_ glide: BrowserSidebarSelectionGlide) {
        // The pieces draw on their own, a pass after the window's layer.
        DispatchQueue.main.async { glide.depart() }
    }
}
