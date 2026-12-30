import SwiftUI

struct BrowserPeekOverlay: View {
    // MARK: - Variables

    let reservedLeadingWidth: CGFloat
    let layoutDirection: LayoutDirection
    let spaceAccess: BrowserSpaceAccessController
    let frameInsets: EdgeInsets
    /// How far down a top bar that hides comes out over the page, which the
    /// card stands clear of.
    let reservedTopHeight: CGFloat
    let shownSidebarRowFrame: (UUID, BrowserSpaceRuntimeAssignment) -> CGRect?
    @State private var model: BrowserPeekModel

    private var sourceIsLocked: Bool {
        guard let space = model.spaceModel else { return false }
        return spaceAccess.isLocked(space)
    }

    private var sourceIsAvailable: Bool {
        model.request.hasSource(in: model.browser) && model.spaceModel != nil
    }

    // MARK: - Initializers

    init(
        request: BrowserPeekRequest,
        browser: BrowserStore,
        pages: BrowserPagePool,
        coordinator: BrowserTransientBrowsingCoordinator,
        reservedLeadingWidth: CGFloat,
        layoutDirection: LayoutDirection,
        spaceAccess: BrowserSpaceAccessController,
        frameInsets: EdgeInsets,
        reservedTopHeight: CGFloat = 0,
        shownSidebarRowFrame: @escaping (UUID, BrowserSpaceRuntimeAssignment) -> CGRect?
    ) {
        self.reservedLeadingWidth = reservedLeadingWidth
        self.layoutDirection = layoutDirection
        self.spaceAccess = spaceAccess
        self.frameInsets = frameInsets
        self.reservedTopHeight = reservedTopHeight
        self.shownSidebarRowFrame = shownSidebarRowFrame
        _model = State(
            initialValue: BrowserPeekModel(
                request: request,
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                coordinator: coordinator
            )
        )
    }

    init(
        model: BrowserPeekModel,
        reservedLeadingWidth: CGFloat,
        layoutDirection: LayoutDirection,
        spaceAccess: BrowserSpaceAccessController,
        frameInsets: EdgeInsets,
        reservedTopHeight: CGFloat = 0,
        shownSidebarRowFrame: @escaping (UUID, BrowserSpaceRuntimeAssignment) -> CGRect?
    ) {
        self.reservedLeadingWidth = reservedLeadingWidth
        self.layoutDirection = layoutDirection
        self.spaceAccess = spaceAccess
        self.frameInsets = frameInsets
        self.reservedTopHeight = reservedTopHeight
        self.shownSidebarRowFrame = shownSidebarRowFrame
        _model = State(initialValue: model)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserTransientOverlayContent(
            requestID: model.request.id,
            space: model.spaceModel,
            browser: model.browser,
            spaceAccess: spaceAccess,
            unavailableSpacePresentation: BrowserPeekVocabulary.unavailableSpace,
            selectSpace: model.selectLockedSpace,
            dismissUnavailable: model.dismissUnavailableRequest
        ) {
            BrowserPeekUnlockedContent(
                model: model,
                reservedLeadingWidth: reservedLeadingWidth,
                layoutDirection: layoutDirection,
                frameInsets: frameInsets,
                reservedTopHeight: reservedTopHeight,
                shownSidebarRowFrame: shownSidebarRowFrame
            )
        }
        .onChange(of: sourceIsLocked, initial: true) { _, isLocked in
            model.setSourceLocked(isLocked)
        }
        .onChange(of: sourceIsAvailable, initial: true) { _, isAvailable in
            model.setSourceAvailable(isAvailable)
        }
    }
}
