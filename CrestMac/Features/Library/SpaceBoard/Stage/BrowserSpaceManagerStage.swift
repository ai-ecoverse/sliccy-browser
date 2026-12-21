import SwiftUI

/// What the Space manager shows, as SwiftUI hands it to its stage.
struct BrowserSpaceManagerStageScene {
    /// The Spaces of the window's workspace, in order.
    let spaces: [SpaceModel]
    /// The Spaces' groups in order, each its primary then its Sub-Spaces.
    let groups: [[UUID]]
    /// The Space whose settings show beside its card.
    let editedID: UUID?
    /// How wide every card is: as wide as the window's sidebar.
    let cardWidth: CGFloat
    /// Whether the Space manager covers the window, which its crossfade
    /// moves toward.
    let covers: Bool
    /// Whether the cards show.
    let showsBoard: Bool
    /// Whether the window's own view is out of sight under the Space manager.
    let hidesWindow: Bool
    /// Whether the Space manager stands over the window.
    let isPresented: Bool
    let pace: BrowserSpaceManagerPace
    let isRightToLeft: Bool
}

/// The Space manager over the window, laid out and moved by its own native
/// stage rather than by SwiftUI: the ground, the canvas, a card for every
/// Space side by side on a board that scrolls, a Space's settings beside its
/// card, and the bar. SwiftUI draws each card, each the Space's page of the
/// sidebar; Core Animation plays every motion between them.
struct BrowserSpaceManagerStage: NSViewRepresentable {
    // MARK: - Variables

    let model: BrowserRootModel
    let drag: BrowserSpaceBoardDrag
    let spaces: [SpaceModel]
    let groups: [[UUID]]
    let editedID: UUID?
    let cardWidth: CGFloat
    let covers: Bool
    let showsBoard: Bool
    let hidesWindow: Bool
    let isPresented: Bool
    let pace: BrowserSpaceManagerPace
    /// The cards show their Spaces' tabs: the Library stays in the window's
    /// sidebar, so theirs never opens.
    let utilityPresentation: BrowserUtilityPresentationState
    let dropViewportID: UUID
    let commandSurfaceNamespace: Namespace.ID
    let tabPromotionNamespace: Namespace.ID
    /// Closes a Space's settings beside its card, or else the Space manager.
    let close: () -> Void

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> BrowserSpaceManagerStageView {
        BrowserSpaceManagerStageView(
            drag: drag, deck: BrowserSpaceBoardDeck(dropViewportID: dropViewportID), bar: bar)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: BrowserSpaceManagerStageView, context: Context)
        -> CGSize?
    {
        // The window gives the stage all of itself; nothing inside is measured.
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    func updateNSView(_ view: BrowserSpaceManagerStageView, context: Context) {
        let state = model.spaceManager
        let actions = BrowserSpaceBoardActions(model: model)
        let sidebar = sidebarContext(actions: actions)
        view.isInert = { [chrome = model.chrome] in chrome.isCommandPalettePresented }
        view.close = close
        view.finishCovering = { [state] in
            if state.covers { state.finishCovering() }
        }
        view.finishDismissing = { [state] in
            if !state.covers { state.finishDismissing() }
        }
        view.makeContext = { [model, drag, groups, commandSurfaceNamespace, tabPromotionNamespace] size, isEditing in
            BrowserSpaceBoardContext(
                browser: model.browser, pages: model.pages, spaceAccess: model.spaceAccess, drag: drag,
                actions: actions, groups: groups, cardSize: size, isEditing: isEditing, sidebar: sidebar,
                commandSurfaceNamespace: commandSurfaceNamespace, tabPromotionNamespace: tabPromotionNamespace)
        }
        view.makeSettings = { [model] space in BrowserSpaceManagerSettings(model: model, space: space) }
        view.show(bar: bar)
        view.update(
            BrowserSpaceManagerStageScene(
                spaces: spaces, groups: groups, editedID: editedID, cardWidth: cardWidth, covers: covers,
                showsBoard: showsBoard, hidesWindow: hidesWindow, isPresented: isPresented, pace: pace,
                isRightToLeft: context.environment.layoutDirection == .rightToLeft))
    }

    static func dismantleNSView(_ view: BrowserSpaceManagerStageView, coordinator: ()) {
        view.stop()
    }

    // MARK: - Actions - Content

    /// The bar along the window's top: the Space manager's name, its
    /// options, a new Space and Done.
    private var bar: BrowserSpaceManagerBar {
        BrowserSpaceManagerBar(
            model: model, addSpace: BrowserSpaceBoardActions(model: model).addSpace,
            done: { [browser = model.browser] in browser.presentSpaceManager(false) })
    }

    /// What the cards' sidebar pages read, as the window's sidebar pages read
    /// the window's: rows that open their tab in its Space and drag with the
    /// Space manager's own sidebar drag, and Edit Space, history and a new
    /// Space through the board.
    private func sidebarContext(actions: BrowserSpaceBoardActions) -> BrowserSidebarContext {
        let browser = model.browser
        var capabilities = BrowserInteractionCapabilities()
        capabilities.pairsRowWithPromotedSurface = false
        // A card's empty space picks the card up rather than moving the window.
        capabilities.movesWindowFromEmptySpace = false
        // A new tab would take the person out of the Space manager.
        capabilities.opensNewTabs = false
        let createSpace: (() -> Void)? = browser.isTemporaryWorkspace ? nil : { actions.addSpace() }
        let chromeActions = BrowserSidebarChromeActions(
            presentSpaceSettings: { actions.openSettings(for: $0.spaceID) },
            presentHistory: { actions.showHistory(of: $0.spaceID) }, createSpace: createSpace)
        let utilityActions = BrowserSidebarUtilityCoordinator(
            browser: browser, pages: model.pages, spaceAccess: model.spaceAccess
        ).actions
        return BrowserSidebarContext(
            sidebarInteraction: drag.rows, browser: browser,
            pageAccess: BrowserSidebarPageAccess(pages: model.pages, browser: browser, spaceAccess: model.spaceAccess),
            spaceAccess: model.spaceAccess, capabilities: capabilities, availableSpaces: spaces,
            utilityPresentation: utilityPresentation,
            utilityActions: utilityActions, utilitySearchText: .constant(""),
            chromeActions: chromeActions,
            selectSpace: { actions.showSpace($0) }, dismissUtilityOnBlankSpace: {})
    }
}
