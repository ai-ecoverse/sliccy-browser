import SwiftUI

/// One component in the editor: a piece of it as the canvas draws one where
/// it starts down a sidebar, on the plate the canvas lays under it, and its
/// name under it. Dragged out, it becomes a new piece where it lands;
/// clicked, it goes where it first fits. One the layout already places, and
/// may place only once, rests dimmed with a check.
struct BrowserLayoutEditorComponentTile: View {
    // MARK: - Static Variables

    /// How tall the room its picture stands in is.
    private static let columnHeight: CGFloat = 96
    /// The room between the picture and the name.
    static let gap: CGFloat = 5
    /// How tall the name's line stands.
    static let nameHeight: CGFloat = 16

    /// How far a placed component fades.
    private static let placedOpacity = 0.5

    // MARK: - Variables

    let part: BrowserLayoutPart
    let isPlaced: Bool
    let session: BrowserLayoutEditorSession
    let pieces: BrowserLayoutPieceContext
    let takesChanges: Bool
    /// How wide the tile stands.
    let width: CGFloat
    /// How the component stands down a sidebar.
    let samples: BrowserLayoutComponentSamples

    @State private var isHovering = false

    /// Whether the tile gives another piece: while the layout takes
    /// changes, any component a layout may hold many of, or one it doesn't
    /// hold yet.
    private var takesMore: Bool {
        takesChanges && (!part.standsOnce || !isPlaced)
    }

    /// Whether the layout already holds the one piece of the component it
    /// may.
    private var isUsedUp: Bool { isPlaced && part.standsOnce }

    /// The plate's shape, the canvas's.
    private var plate: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserLayoutPlan.plateRadius, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: Self.gap) {
            picture
                // Fades as one image, so a card never shows the one behind it.
                .compositingGroup()
                .opacity(isUsedUp ? Self.placedOpacity : 1)
                // The check stands over the plate's corner, as a piece's
                // remove badge does, clear of what the picture shows.
                .overlay(alignment: .topTrailing) {
                    if isUsedUp {
                        BrowserLayoutEditorBadge(symbol: "checkmark")
                            .offset(x: BrowserLayoutEditorTray.badgeReach, y: -BrowserLayoutEditorTray.badgeReach)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.columnHeight)
            Text(part.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isUsedUp ? .secondary : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(height: Self.nameHeight)
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .overlay {
            BrowserLayoutEditorTileGrip(
                part: part, lifts: takesMore, session: session,
                click: takesMore ? { session.add(part) } : nil, hoverChanged: { isHovering = $0 })
        }
        .animation(CrestMotion.hover, value: isHovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(part.title))
        .accessibilityValue(isPlaced ? Text("In the layout") : Text(""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if takesMore { session.add(part) } }
    }

    /// The component on the Space's colours, down a sidebar, on its plate,
    /// lit as the canvas lights a piece under the pointer.
    private var picture: some View {
        sample
            .background { plate.fill(isHovering && takesMore ? CrestColor.hover : CrestColor.chromeSurface) }
            .clipShape(plate)
            // The Space's ink, as the canvas gives its pieces.
            .modifier(
                SpaceForegroundBlend(
                    spaces: pieces.sidebar.availableSpaces, selectedSpaceID: pieces.model.browser.selectedSpaceID)
            )
            .modifier(
                SpacePagerColorScheme(spaces: pieces.sidebar.availableSpaces, shown: pieces.model.browser.shownSpace)
            )
            .allowsHitTesting(false)
    }

    /// The component as a piece of it starts down a sidebar, or a group, which
    /// stands only in a row, as the canvas draws an empty one there.
    @ViewBuilder private var sample: some View {
        if BrowserLayoutComponentSamples.standsInBothForms(part.kind) {
            BrowserLayoutComponentColumnSample(
                kind: part.kind, size: samples.columnSize(of: part.kind),
                room: CGSize(width: width, height: Self.columnHeight), pieces: pieces)
        } else {
            BrowserPinnedTabPlace(cornerRadius: BrowserLayoutPlan.plateRadius)
                .overlay { BrowserLayoutEditorGroupMark() }
                .padding(BrowserLayoutEditorCanvas.plateInset)
                .frame(width: BrowserLayoutGrid.standard.span(1), height: BrowserLayoutPlan.fieldHeight)
        }
    }
}

extension BrowserLayoutEditorComponentTile: @MainActor Equatable {
    /// A tile is equal to one of the same component, placed alike, as wide,
    /// in the same editor: what it draws of the Space it reads itself.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.part == rhs.part && lhs.isPlaced == rhs.isPlaced && lhs.session === rhs.session
            && lhs.takesChanges == rhs.takesChanges && lhs.width == rhs.width
    }
}
