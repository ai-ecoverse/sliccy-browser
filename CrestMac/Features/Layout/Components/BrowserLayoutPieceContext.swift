import SwiftUI

/// What every piece of a customized layout draws from: the window, its
/// sidebar's context, and the window's buttons.
struct BrowserLayoutPieceContext {
    // MARK: - Types

    /// The page of a Space that pieces stand on among the Space's own.
    struct SpacePage {
        let space: SpaceModel
        /// Whether the window shows the Space, rather than one beside it
        /// that a swipe slides in.
        let isShown: Bool
    }

    // MARK: - Variables

    let model: BrowserRootModel
    let sidebar: BrowserSidebarContext
    private(set) var plan: BrowserLayoutPlan
    let windowControls: BrowserWindowControlsAnchor
    let commandSurfaceNamespace: Namespace.ID
    let libraryFlyout: BrowserSidebarLibraryFlyoutPresentation
    /// Whether the region's Space Selector stands open.
    let spaceSelector: BrowserLayoutPlatePresentation
    /// Whether the region's Extensions list stands open.
    let extensionsList: BrowserLayoutPlatePresentation
    /// Whether the pieces stand in the layout editor and it takes changes.
    private(set) var takesChanges = false
    /// Whether the pieces are drawn in the layout editor, where they stand
    /// for the controls rather than act.
    private(set) var isInEditor = false
    /// The Space's page the pieces stand on, which the pager slides whole, or
    /// nil where they stand in the window's own chrome.
    private(set) var spacePage: SpacePage?

    // MARK: - Actions - Editing

    /// The context with every piece in the editor, which `takesChanges` or
    /// only shows the layout.
    func editing(takesChanges: Bool) -> Self {
        var context = self
        context.takesChanges = takesChanges
        context.isInEditor = true
        return context
    }

    /// The context as `plan` places the pieces, where a piece stands in a
    /// layout the editor drafts.
    func planned(_ plan: BrowserLayoutPlan) -> Self {
        var context = self
        context.plan = plan
        return context
    }

    // MARK: - Actions - The Space the Pieces Show

    /// The context of pieces that stand on `page`.
    func standing(on page: SpacePage) -> Self {
        var context = self
        context.spacePage = page
        return context
    }

    /// The Space the pieces show: the one whose page they stand on, or the
    /// one the window shows.
    @MainActor var space: SpaceModel? { spacePage?.space ?? model.browser.shownSpace }

    /// Whether the pieces stand on the page of a Space the window doesn't
    /// show. They draw as they do once it shows the Space, so nothing changes
    /// as the page lands, and leave what only one control in the window may
    /// hold to the shown page's.
    var isBeside: Bool { spacePage?.isShown == false }

    /// The Space swipe the pieces page with. None in the editor, or on a
    /// Space's page, which carries its pieces along.
    @MainActor var swipe: BrowserLayoutSpaceSwipe? {
        isInEditor || spacePage != nil ? nil : model.layoutSwipe
    }

    /// Whether the Space the pieces show is locked, so nothing of its
    /// browsing shows.
    @MainActor var isSpaceLocked: Bool {
        guard let space else { return false }
        return sidebar.spaceAccess.isLocked(space)
    }

    /// The page `space` shows, which its extensions run on.
    @MainActor func page(shownIn space: SpaceModel) -> BrowserPage? {
        guard let tabID = model.browser.selectedTabID(in: space.id) else { return nil }
        return model.pages.activePage(
            matching: BrowserTabRuntimeAssignment(tabID: tabID, spaceID: space.id, profileID: space.profileID))
    }

    /// Whether the window shows a site's page once it shows the Space, rather
    /// than a Start Page.
    @MainActor var showsSite: Bool {
        guard let space, !isSpaceLocked, !model.pages.requiresStartPageOnEntry(to: space) else { return false }
        return model.browser.focusedCard(in: space)?.url?.isEmpty == false
    }

    /// How many extensions the Space has pinned, a cell each, and none while
    /// it is locked.
    @MainActor var extensionPins: Int {
        guard let space, !isSpaceLocked else { return 0 }
        return BrowserEngineLayoutExtensions.pinCount(in: space, page: page(shownIn: space), browser: model.browser)
    }

    /// Whether the Space the pieces show has extensions to list: not while it
    /// is locked, nor on an engine that runs none.
    @MainActor var listsExtensions: Bool {
        guard let space, !isSpaceLocked else { return false }
        return BrowserEngineExtensionsList.offers(space, page: page(shownIn: space), browser: model.browser)
    }

    /// The widget in front of the deck of `runtime`, which a piece of `kind`
    /// shows across a bar or down a rail, and which a private window never
    /// shows.
    @MainActor func frontWidget(
        of kind: LayoutPieceKind, in runtime: BrowserSidebarWidgetRuntime?
    ) -> BrowserSidebarWidgetInstance? {
        guard kind.isConditional, !model.browser.isPrivateBrowsing, let runtime else { return nil }
        let instances = runtime.instances(capabilities: BrowserSidebarWidgetTabs.capabilities)
        return instances.first { $0.id == runtime.carouselSelection } ?? instances.first
    }

    /// Whether a list the address field's `button` opens is out over the
    /// page: the extensions, or the new files where they pile on it.
    @MainActor func showsList(of button: LayoutHeldButton) -> Bool {
        button.command == .listExtensions
            ? extensionsList.phase.isListed : button.id == plan.newFilesCarrier && libraryFlyout.isInUse
    }

    /// The context for a piece lifted off the layout, which draws as it
    /// stands in the editor but is not itself editable.
    var lifted: Self {
        var context = self
        context.takesChanges = false
        context.isInEditor = true
        return context
    }
}
