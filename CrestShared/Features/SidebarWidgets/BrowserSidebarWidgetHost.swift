import SwiftUI

extension EnvironmentValues {
    @Entry var browserSidebarWidgetRuntime: BrowserSidebarWidgetRuntime? = nil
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

    let capabilities: BrowserSidebarWidgetCapabilities
    let activateMediaSession: (BrowserTabRuntimeAssignment) -> Void
    let ownerFaviconData: (BrowserTabRuntimeAssignment) -> Data?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserInteractionCapabilities) private var interaction
    @Environment(\.browserSidebarWidgetRuntime) private var runtime
    @State private var visibleInstanceID: BrowserSidebarWidgetID?

    var body: some View {
        if !instances.isEmpty {
            deck
                .padding(.horizontal, BrowserSidebarMetrics.layerInset)
                .contextMenu { looksMenu }
                .overlay(alignment: .trailing) {
                    if instances.count > 1 {
                        BrowserSidebarWidgetDeckStepper(
                            instances: instances,
                            selectedInstanceID: visibleInstanceID,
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
                .onChange(of: instanceIDs, initial: true) {
                    reconcileSelection()
                }
                .onChange(of: runtimeSelection) { _, selectedID in
                    guard selectedID != visibleInstanceID else { return }
                    withAnimation(deckAnimation) {
                        visibleInstanceID = selectedID
                    }
                }
                .onChange(of: visibleInstanceID) { _, selectedID in
                    guard let selectedID, selectedID != runtimeSelection else {
                        return
                    }
                    runtime?.selectCarouselInstance(
                        selectedID,
                        visibleInstances: instances
                    )
                }
        }
    }

    /// The widgets in the look the deck shows: the front one's compact face
    /// alone, or the deck of cards or stacked faces.
    @ViewBuilder private var deck: some View {
        if !look.showsCards, !metrics.stacksFaces, let front {
            BrowserSidebarWidgetCompactFace(
                instance: front, perform: perform, activateMediaSession: activateMediaSession,
                showFull: { choose(.full) }
            )
            .id(front.id)
            .transition(.opacity)
        } else {
            BrowserSidebarWidgetDeck(
                instances: instances,
                selectedInstanceID: visibleInstanceID,
                perform: perform,
                activateMediaSession: activateMediaSession,
                ownerFaviconData: ownerFaviconData,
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

    private var front: BrowserSidebarWidgetInstance? {
        instances.first { $0.id == visibleInstanceID } ?? instances.first
    }

    /// Shows the deck in `choice`, the room around it following in one
    /// motion.
    private func choose(_ choice: WidgetLook) {
        withAnimation(deckAnimation) {
            BrowserDeviceAppearanceStore.shared.send(ChooseWidgetLook(look: choice))
        }
    }

    private var instances: [BrowserSidebarWidgetInstance] {
        runtime?.instances(capabilities: capabilities) ?? []
    }

    private var instanceIDs: [BrowserSidebarWidgetID] {
        instances.map(\.id)
    }

    private var runtimeSelection: BrowserSidebarWidgetID? {
        runtime?.carouselSelection
    }

    private var deckAnimation: Animation? {
        CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion)
    }

    private func reconcileSelection() {
        withAnimation(deckAnimation) {
            runtime?.reconcileCarouselSelection(visibleInstances: instances)
            visibleInstanceID = runtime?.carouselSelection ?? instances.first?.id
        }
    }

    private func select(_ instanceID: BrowserSidebarWidgetID) {
        guard instanceID != visibleInstanceID else { return }
        withAnimation(deckAnimation) {
            runtime?.selectCarouselInstance(
                instanceID,
                visibleInstances: instances
            )
            visibleInstanceID = instanceID
        }
    }

    private func cycle(_ direction: BrowserSidebarWidgetCarouselDirection) {
        guard
            let nextID = direction.adjacentID(to: visibleInstanceID, in: instances)
        else { return }
        select(nextID)
    }

    private func perform(
        _ action: BrowserSidebarWidgetAction,
        on instanceID: BrowserSidebarWidgetID
    ) {
        runtime?.perform(action, on: instanceID)
    }
}
