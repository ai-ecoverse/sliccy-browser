import SwiftUI

struct BrowserPeekUnlockedContent: View {
    // MARK: - Variables

    let model: BrowserPeekModel
    let reservedLeadingWidth: CGFloat
    let layoutDirection: LayoutDirection
    let installsKeyboardMonitor: Bool
    let frameInsets: EdgeInsets
    let reservedTopHeight: CGFloat
    /// In the sidebar reorder space.
    let shownSidebarRowFrame: (UUID, BrowserSpaceRuntimeAssignment) -> CGRect?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.browserWindowCornerRadius) private var windowCornerRadius
    @State private var retainedMotionState: BrowserPeekMotionState?
    /// The stage the card moves on and the scrim fades on.
    @State private var stage = BrowserPeekStage()
    @State private var surfaceFrame: CGRect = .zero

    private var presentationState: BrowserTransientPresentationState {
        BrowserTransientPresentationState(
            arrangement: .pointer,
            reservedLeadingWidth: reservedLeadingWidth,
            layoutDirection: layoutDirection,
            isCardVisible: true,
            isCardExpanded: !model.isPullStaged,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency,
            presentationPhase: model.isPullStaged ? .staged : .committed,
            sourcePresentation: .resolved(model.request.sourcePresentation),
            // Keep the outgoing card and its presentation intact while
            // the coordinator removes the request and SwiftUI fades it out.
            motionState: model.motionState ?? retainedMotionState,
            dimsBackground: model.browser.linkPreferences.preferences.dimsPageBehindPeek,
            scrimInsets: frameInsets,
            scrimCornerRadius: BrowserChromeAppearance.device(windowCornerRadius: windowCornerRadius).pageCornerRadius,
            reservedTopHeight: reservedTopHeight,
            cardShare: CGFloat(BrowserDeviceAppearanceStore.shared.peekSize)
        )
    }

    private var shownPage: BrowserPage? { model.page ?? model.departingPage }

    private var pageStatus: BrowserTransientPageStatus {
        BrowserTransientPageStatus(
            hasPage: (shownPage != nil && model.pages != nil) || model.departingSnapshot != nil,
            wasReleasedForMemoryPressure:
                model.pageLease?.wasReleasedForMemoryPressure == true,
            webContentOwnsReveal: true
        )
    }

    private var actions: BrowserTransientCardActions {
        BrowserTransientCardActions(
            dismiss: dismiss,
            promote: promote,
            promoteInBackground: promoteInBackground,
            heldKeysOpenInBackground: { [model] in model.opensInBackground(.clickWithHeldKeys) },
            restore: model.restorePage
        )
    }

    // The tab already holds the page while its card closes into the row, so
    // the card goes once it has faded rather than after the spring's settle.
    private var returnDuration: TimeInterval {
        let pace = BrowserPeekPace.chosen
        return model.isClosingIntoBackgroundTab ? pace.returnFadeDuration : pace.settlingDuration
    }

    private var dismissAnimation: Animation? {
        CrestMotion.peekDismissal.unlessReducingMotion(reduceMotion)
    }

    // MARK: - Initializers

    init(
        model: BrowserPeekModel,
        reservedLeadingWidth: CGFloat,
        layoutDirection: LayoutDirection,
        frameInsets: EdgeInsets,
        reservedTopHeight: CGFloat = 0,
        installsKeyboardMonitor: Bool = true,
        shownSidebarRowFrame: @escaping (UUID, BrowserSpaceRuntimeAssignment) -> CGRect?
    ) {
        self.model = model
        self.reservedLeadingWidth = reservedLeadingWidth
        self.layoutDirection = layoutDirection
        self.frameInsets = frameInsets
        self.reservedTopHeight = reservedTopHeight
        self.installsKeyboardMonitor = installsKeyboardMonitor
        self.shownSidebarRowFrame = shownSidebarRowFrame
        _retainedMotionState = State(initialValue: model.motionState)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserTransientSurface(
            state: presentationState,
            pageStatus: pageStatus,
            browser: model.browser,
            selectedSpaceID: model.request.spaceID,
            vocabulary: .peek,
            actions: actions,
            stage: stage
        ) {
            webContent
        }
        .modifier(taskLifecycle)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
        } action: { frame in
            surfaceFrame = frame
        }
        // A card on its way out takes no more clicks.
        .allowsHitTesting(!model.isPullStaged && model.motionState?.returnsToSource != true)
        .onChange(of: model.motionState) { _, state in
            if let state { retainedMotionState = state }
        }
        .task(id: model.iconFollower.moment) { await model.iconFollower.follow(model.iconFollower.moment) }
        .task(id: model.motionState?.releasedAt) {
            guard model.motionState?.returnsToSource == true else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : returnDuration))
            guard !Task.isCancelled else { return }
            model.finishReturningPull()
        }
        .modifier(
            BrowserPeekInputLifecycleModifier(
                model: model,
                dismiss: dismiss,
                installsKeyboardMonitor: installsKeyboardMonitor
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Peek from \(model.request.sourceTitle)")
    }

    /// The window's own web content, handed to the shared card. The page and
    /// the pool that owns it are macOS types, so they never cross into the
    /// shared surface.
    @ViewBuilder
    private var webContent: some View {
        if let departingSnapshot = model.departingSnapshot {
            Image(nsImage: departingSnapshot)
                .resizable()
        } else if let page = shownPage, let pages = model.pages {
            BrowserWebContentView(
                page: page,
                browser: model.browser,
                pages: pages,
                spaceAccess: model.spaceAccess
            )
            .environment(\.spaceChromeAccent, model.spaceModel?.settings.paint.primary.color)
        }
    }

    private var taskLifecycle: BrowserPeekTaskLifecycleModifier {
        BrowserPeekTaskLifecycleModifier(requestID: model.request.id, present: presentCard)
    }

    // MARK: - Actions - Presentation

    /// Makes the card's page once the card's first frame is on its way to
    /// the screen, so the card grows while its page is made rather than
    /// waiting for it.
    private func presentCard() async {
        await BrowserNextFrameCommit.wait()
        guard !Task.isCancelled else { return }
        _ = model.preparePage(isActive: scenePhase == .active)
    }

    /// Closes the card back into the link it grew out of, as its opening ran
    /// in reverse, while the scrim fades. With Reduce Motion, or where it
    /// cannot, it fades out.
    private func dismiss() {
        var closesIntoSource = false
        withAnimation(dismissAnimation) {
            closesIntoSource = !reduceMotion && model.closeIntoSource()
        }
        guard !closesIntoSource else { return }
        withAnimation(dismissAnimation) {
            model.dismiss()
        }
    }

    // MARK: - Actions - Keeping the Page

    private func promote(_ assignment: BrowserSpaceRuntimeAssignment) {
        if model.opensInBackground(.currentClick) {
            promoteInBackground(assignment)
        } else {
            _ = model.promote(to: assignment)
        }
    }

    private func promoteInBackground(_ assignment: BrowserSpaceRuntimeAssignment) {
        let surfaceFrame = surfaceFrame
        guard surfaceFrame.width > 0, surfaceFrame.height > 0, !reduceMotion else {
            _ = model.promoteInBackground(to: assignment)
            return
        }
        model.closeIntoBackgroundTab(assignment) { [shownSidebarRowFrame] tabID in
            shownSidebarRowFrame(tabID, assignment).map { rowFrame in
                CGPoint(
                    x: (rowFrame.midX - surfaceFrame.minX) / surfaceFrame.width,
                    y: (rowFrame.midY - surfaceFrame.minY) / surfaceFrame.height)
            }
        }
    }
}
