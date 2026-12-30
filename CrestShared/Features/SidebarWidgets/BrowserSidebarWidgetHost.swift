import SwiftUI

extension EnvironmentValues {
    @Entry var browserSidebarWidgets: BrowserSidebarWidgets? = nil
    @Entry var browserApplicationIcon: Image? = nil
    /// Switches the deck to its compact faces, where the deck offers its
    /// looks; a full card shows a chevron for it while its controls show.
    @Entry var browserSidebarWidgetShowCompact: (() -> Void)? = nil
    /// Whether the front card shows the controls that wait for the pointer:
    /// while it is over the card, or always for a finger.
    @Entry var browserSidebarWidgetShowsCardControls = false
}

/// Presents the application widget deck independently of the selected Space.
struct BrowserSidebarWidgetHost: View {
    /// Whether a sidebar shows the deck: only while it is presented, and never
    /// in a private window.
    static func isShown(
        sidebarIsPresented: Bool,
        isPrivateBrowsing: Bool
    ) -> Bool {
        sidebarIsPresented && !isPrivateBrowsing
    }

    let showTab: (BrowserTabRuntimeAssignment) -> Void
    let faviconData: (BrowserTabRuntimeAssignment) -> Data?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserInteractionCapabilities) private var interaction
    @Environment(\.browserSidebarWidgets) private var widgets

    var body: some View {
        if let deck = widgets?.deck, !deck.cards.isEmpty {
            presented(deck)
                .animation(deckAnimation, value: deck.selectedID)
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .contextMenu { looksMenu }
                .overlay(alignment: .trailing) {
                    if deck.cards.count > 1 {
                        BrowserSidebarWidgetDeckStepper(
                            deck: deck,
                            select: select,
                            cycle: cycle,
                            keepsPageIndicator: !look.showsCards && metrics.stacksFaces
                        )
                        .frame(width: BrowserSidebarWidgetDeckStyle.sideStepperRailWidth)
                        .offset(
                            x: BrowserSidebarWidgetDeckStyle.sideStepperExternalOffset
                        )
                    }
                }
                .padding(.top, CrestSpacing.small)
                .padding(.bottom, CrestSpacing.extraSmall)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sidebar Widgets")
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(with: .move(edge: .bottom))
                )
        }
    }

    /// The widgets in the look the deck shows: the front one's compact face
    /// alone, or the deck of cards or stacked faces.
    @ViewBuilder
    private func presented(_ deck: SidebarWidgetDeck) -> some View {
        if !look.showsCards, !metrics.stacksFaces, let front = widgets?.front {
            BrowserSidebarWidgetCompactFace(card: front, source: source, showFull: { choose(.full) })
                .id(front.id)
                .transition(.opacity)
        } else {
            BrowserSidebarWidgetDeck(
                deck: deck,
                source: source,
                cycle: cycle,
                look: look,
                showFull: { choose(.full) }
            )
            .environment(\.browserSidebarWidgetShowCompact, { choose(.compact) })
            .transition(.opacity)
        }
    }

    /// Compact and Full, where the chevrons between them wait for the
    /// pointer. A finger always has the chevrons, and a menu that opens on a
    /// hold would get in the way of dragging the deck.
    @ViewBuilder private var looksMenu: some View {
        if !metrics.keepsControlsShown {
            ForEach(WidgetLook.all, id: \.self) { choice in
                Button {
                    choose(choice)
                } label: {
                    Label {
                        Text(choice.title)
                    } icon: {
                        Image(systemName: choice.symbol)
                    }
                }
                .disabled(choice == look)
            }
            .crestMenuActionLabelStyle()
        }
    }

    private var metrics: BrowserSidebarWidgetMetrics { interaction.widgetMetrics }

    /// The look the deck shows: the one the person picked, or the one their
    /// platform starts with.
    private var look: WidgetLook { BrowserDeviceAppearanceStore.shared.widgetLook }

    private var source: BrowserSidebarWidgetSource {
        BrowserSidebarWidgetSource(widgets: widgets, showTab: showTab, faviconData: faviconData)
    }

    /// Shows the deck in `choice`, the room around it following in one
    /// motion.
    private func choose(_ choice: WidgetLook) {
        withAnimation(deckAnimation) {
            BrowserDeviceAppearanceStore.shared.send(ChooseWidgetLook(look: choice))
        }
    }

    private var deckAnimation: Animation? {
        CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion)
    }

    private func select(_ id: String) {
        withAnimation(deckAnimation) { widgets?.select(id) }
    }

    private func cycle(_ direction: BrowserSidebarWidgetCarouselDirection) {
        guard let nextID = widgets.flatMap({ direction.adjacentID(in: $0.deck) }) else { return }
        select(nextID)
    }
}
