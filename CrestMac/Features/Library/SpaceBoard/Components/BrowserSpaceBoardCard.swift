import SwiftUI

/// The sizes the board of every Space lays its cards out with. A card is as
/// wide as the window's sidebar, which the board's context carries.
enum BrowserSpaceBoardMetrics {
    /// How far apart the cards stand: twice a group's card's padding and
    /// that again, so two groups' cards side by side stand as far apart as
    /// each stands out past its own cards.
    static let gap = CrestSpacing.extraExtraLarge
    static let margin = CrestSpacing.extraLarge
    /// How far the pointer moves while pressed before a press carries the
    /// card: farther than a row needs to lift, so a press on a row lifts
    /// the row.
    static let cardLiftDistance: CGFloat = 8
    /// How tall the strip along a card's foot that holds its grabber is, as
    /// tall as the Space switcher it stands in for.
    static let grabberStripHeight: CGFloat = 34
    static let grabberSize = CGSize(width: 36, height: 5)
    /// How far past its group's last place, in places, a Sub-Space is pulled
    /// before it comes out of the group.
    static let groupBreakaway: CGFloat = 0.6
    /// How much of the pull past its group a Sub-Space follows until then.
    static let groupGive: CGFloat = 0.25
    /// How near the board's edge, in points, a carried item scrolls the
    /// board, and how far the board scrolls each frame at the edge itself.
    static let edgeScrollZone: CGFloat = 72
    static let edgeScrollStep: CGFloat = 18
    /// How far the card under a group of Spaces stands out past the group's
    /// cards on every side.
    static let groupTrayPadding = CrestSpacing.small
    /// How far past the board's edge a card starts as the cards are dealt,
    /// so its shadow starts hidden too.
    static let dealClearance: CGFloat = 24
}

/// A Space as a card of the Space manager: the Space's page of the window's
/// sidebar, drawn by the sidebar's own code on the floating sidebar's card,
/// without the window's buttons and address field, and with a grabber where
/// the Space switcher would be, between a trash that deletes the Space once
/// the person confirms it and a gear that opens the Space's settings, as
/// Edit Space does, all in the Space's ink as its sidebar is. That strip's
/// menu offers everything Settings offers for the Space. Its rows act on
/// the Space as the sidebar's do, opening one shows it in its Space, and it
/// offers no new tab, which would leave the Space manager. Its rows drag with
/// the sidebar's own drag, within the card or onto another Space's card, and a drag from the grabber or anywhere else on
/// the card carries the card itself to a new place in the order, except
/// while a Space's settings show beside its card. A locked
/// Space's card stays blurred, as its sidebar does, under the prompt to
/// unlock it, and takes nothing dropped on it.
struct BrowserSpaceBoardCard: View {
    // MARK: - Types

    /// What the press under way does with the card.
    private enum Press {
        /// No press has moved the card's way yet.
        case idle
        /// The pointer has moved far enough, and the card waits a pointer
        /// event for a row of it to lift first.
        case waiting
        /// The press carries the card to a new place in the order.
        case carrying
        /// A row of the card took the press, which the card leaves alone.
        case yielding
    }

    // MARK: - Variables

    let space: SpaceModel
    let context: BrowserSpaceBoardContext

    @State private var press = Press.idle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let isLocked = context.spaceAccess.isLocked(space)
        let sidebar = self.sidebar
        BrowserSidebarSpacePage(
            space: space, isSelected: true, context: sidebar, pages: context.pages,
            openNewTab: { [actions = context.actions, id = space.id] in actions.openNewTab(in: id) },
            commandSurfaceNamespace: context.commandSurfaceNamespace,
            tabPromotionNamespace: context.tabPromotionNamespace
        )
        // As the window's sidebar starts its page, so a selected pin's glow
        // has room above it.
        .padding(.top, BrowserTabSelectionGlow.outset)
        .frame(width: context.cardSize.width, height: context.cardSize.height)
        .overlay {
            if isLocked {
                BrowserSpaceAccessView(
                    space: space, spaces: [], accessController: context.spaceAccess, selectSpace: { _ in },
                    presentation: .contentOverlay)
            }
        }
        .overlay(alignment: .bottom) {
            if !context.isEditing { foot(isLocked: isLocked).transition(.opacity) }
        }
        .simultaneousGesture(lift, isEnabled: !context.isEditing)
        .modifier(
            BrowserSidebarCardSurface(showsShadow: !reduceTransparency, showsBorder: false) {
                BrowserFloatingSidebarCardBackground(space: space)
            }
        )
        .environment(\.sidebarSpaceActsAsShown, true)
        .environment(\.browserInteractionCapabilities, sidebar.capabilities)
        .environment(context.sidebar.sidebarInteraction)
        .modifier(BrowserSpaceBoardWindowScheme())
    }

    // MARK: - Actions - Sidebar

    /// What the card's page of the sidebar reads: the board's, except that
    /// only the card of the Space the window shows picks several rows at
    /// once, since the window's selection and the batch actions on it belong
    /// to that Space. A modifier-click on another card opens its row.
    private var sidebar: BrowserSidebarContext {
        var sidebar = context.sidebar
        sidebar.capabilities.supportsMultiSelection = space.id == sidebar.browser.selectedSpaceID
        return sidebar
    }

    // MARK: - Actions - Foot

    /// The strip along the card's foot, in the Space's ink: the grabber
    /// across it, and while the Space is unlocked, the trash at its start
    /// and the gear that opens the Space's settings at its end.
    private func foot(isLocked: Bool) -> some View {
        let actions = context.actions
        let id = space.id
        return ZStack {
            grabber
            if !isLocked {
                HStack(spacing: 0) {
                    Button("Delete Space", systemImage: "trash", role: .destructive) { actions.deleteSpace(id) }
                        .help("Delete Space")
                        .disabled(!actions.canDelete(id))
                        .accessibilityIdentifier("space-board-delete")
                    Spacer(minLength: 0)
                    Button("Space Settings", systemImage: "gearshape") { actions.openSettings(for: id) }
                        .help("Space Settings")
                        .accessibilityIdentifier("space-board-settings")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(CrestChromeButtonStyle())
                .padding(.horizontal, CrestSpacing.small)
            }
        }
        .modifier(SpaceColorScheme(branding: space.settings.look))
        .contextMenu {
            if !isLocked { menu }
        }
    }

    /// Everything that can be done to the Space, as its row in Settings
    /// offers it: renaming it, its look, its place, its group, its lock and
    /// deleting it, each asking first where Settings asks.
    private var menu: some View {
        let actions = context.actions
        let drag = context.drag
        return BrowserSettingsSpaceMenu(
            browser: context.browser, space: space, spaceAccess: context.spaceAccess, openSpace: actions.openSpace,
            addSubSpace: actions.addSubSpace(after:), requestDeletion: actions.requestDeletion,
            requestGroupChange: { drag.pendingGroupChange = $0 }
        )
        .crestMenuActionLabelStyle()
    }

    // MARK: - Actions - Dragging

    /// The grabber along the card's foot, which picks the card up at once.
    private var grabber: some View {
        BrowserSpaceBoardGrabber()
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if press == .idle, !context.drag.isDragging {
                            beginCarrying(at: value.startLocation)
                        }
                        if press == .carrying { context.drag.move(to: value.location) }
                    }
                    .onEnded { _ in finishCarrying() }
            )
            .accessibilityLabel("Move Space")
    }

    /// Picks the card up once the pointer moves farther than a row's lift
    /// needs, from anywhere on it but a row, and carries it to a new place in
    /// the order until the press ends. A press on a row is the row's, even
    /// one that cannot lift. A row's lift can begin with the same pointer
    /// event as the card's or the next, so the card waits one event before
    /// it lifts, and lets go if a row lifts after all. A press that never
    /// moves is the sidebar's own.
    private var lift: some Gesture {
        let drag = context.drag
        let rows = context.sidebar.sidebarInteraction.sidebarReorderState
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        return DragGesture(minimumDistance: BrowserSpaceBoardMetrics.cardLiftDistance, coordinateSpace: .global)
            .onChanged { value in
                if rows.hasLiftInFlight, press != .yielding {
                    if press == .carrying { drag.cancel() }
                    press = .yielding
                }
                switch press {
                case .idle:
                    let start = value.startLocation
                    let pressesRow = rows.restingRows(in: assignment).contains { $0.frame.contains(start) }
                    press = drag.isDragging || pressesRow ? .yielding : .waiting
                case .waiting:
                    guard !drag.isDragging else {
                        press = .yielding
                        return
                    }
                    beginCarrying(at: value.startLocation)
                    drag.move(to: value.location)
                case .carrying:
                    drag.move(to: value.location)
                case .yielding:
                    return
                }
            }
            .onEnded { _ in finishCarrying() }
    }

    /// Picks the card up with the pointer at `location`.
    private func beginCarrying(at location: CGPoint) {
        context.drag.carry(
            space.id, at: location, groups: context.groups, stride: context.stride,
            isRightToLeft: layoutDirection == .rightToLeft, joinsGroups: context.browser.canJoinGroup(space))
        press = context.drag.carry == nil ? .yielding : .carrying
    }

    /// Lets the card go where it was carried, where it settles.
    private func finishCarrying() {
        let carried = press == .carrying
        press = .idle
        guard carried else { return }
        let drag = context.drag
        withAnimation(CrestMotion.collection) {
            guard let result = drag.end() else { return }
            context.actions.commit(result.spaceID, placement: result.placement)
        } completion: {
            drag.finishSettling()
        }
    }
}

/// The grabber along a Space card's foot, where the Space switcher stands
/// in the window's sidebar: a short bar across a strip the width of the card,
/// which shows the card can be picked up and grows stronger while the
/// pointer is over the strip.
private struct BrowserSpaceBoardGrabber: View {
    @State private var isHovering = false

    var body: some View {
        Capsule()
            .fill(isHovering ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tertiary))
            .frame(
                width: BrowserSpaceBoardMetrics.grabberSize.width, height: BrowserSpaceBoardMetrics.grabberSize.height
            )
            .frame(maxWidth: .infinity)
            .frame(height: BrowserSpaceBoardMetrics.grabberStripHeight)
            .contentShape(.rect)
            .animation(CrestMotion.hover, value: isHovering)
            .onHover { isHovering = $0 }
            .pointerStyle(.grabIdle)
    }
}

/// Draws in the window's own appearance: a card, under the Space's own that
/// its content takes, as a Space's sidebar is drawn over the window, and
/// what lies on the Space manager's ground, which is the window's.
struct BrowserSpaceBoardWindowScheme: ViewModifier {
    @Environment(\.deviceColorScheme) private var deviceColorScheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, deviceColorScheme ?? colorScheme)
    }
}

/// The card after the last Space's, which adds a Space: as large as a
/// Space's card, drawn on the Space manager's ground in the window's ink.
struct BrowserSpaceBoardNewSpaceCard: View {
    let size: CGSize
    let addSpace: () -> Void

    var body: some View {
        Button(action: addSpace) {
            VStack(spacing: CrestSpacing.small) {
                Image(systemName: "plus")
                    .font(.title3.weight(.medium))
                Text("New Space")
                    .font(.callout.weight(.medium))
            }
            .frame(width: size.width, height: size.height)
            .contentShape(.rect)
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: nil, cornerRadius: BrowserSidebarPresentation.floatingCardCornerRadius,
                showsRestingFill: true)
        )
        .foregroundStyle(.primary)
        .modifier(BrowserSpaceBoardWindowScheme())
    }
}
