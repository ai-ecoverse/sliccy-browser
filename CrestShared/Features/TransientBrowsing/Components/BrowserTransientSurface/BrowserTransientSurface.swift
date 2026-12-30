import SwiftUI

/// The whole of a transient overlay below its lock: the scrim, and the card
/// standing on it, which grows out of the link it came from.
struct BrowserTransientSurface<WebContent: View, LinkMenuAnchor: View, Stage: BrowserTransientStage>: View {
    let state: BrowserTransientPresentationState
    let pageStatus: BrowserTransientPageStatus
    let browser: BrowserStore
    let selectedSpaceID: UUID
    let vocabulary: BrowserTransientOverlayVocabulary
    let actions: BrowserTransientCardActions
    /// What plays the scrim's fade and the card's motion.
    let stage: Stage
    @ViewBuilder let webContent: () -> WebContent
    /// The shell's control a Peek's link menu opens from.
    @ViewBuilder let linkMenuAnchor: (BrowserPeekLinkMenuPresentation) -> LinkMenuAnchor

    var body: some View {
        // The stack's insets keep the card clear of the safe area, so the
        // surface takes the whole container; laid out inside the safe area
        // as well, the card would keep clear of it twice.
        GeometryReader { safeAreaProxy in
            surface(safeAreaInsets: Self.safeAreaInsets(of: safeAreaProxy))
                .ignoresSafeArea()
        }
    }

    /// The container's safe area, with its top edge below the controls a
    /// resizable iPad window keeps in a top corner. A corner the side's own
    /// inset already clears, such as a status bar beside the page, leaves the
    /// top edge where it is.
    private static func safeAreaInsets(of proxy: GeometryProxy) -> EdgeInsets {
        var insets = proxy.safeAreaInsets
        // Before macOS 26 a Mac window keeps nothing in its corners.
        guard #available(macOS 26, *) else { return insets }
        let corners = proxy.containerCornerInsets
        if corners.topLeading.width > insets.leading {
            insets.top = max(insets.top, corners.topLeading.height)
        }
        if corners.topTrailing.width > insets.trailing {
            insets.top = max(insets.top, corners.topTrailing.height)
        }
        return insets
    }

    private func surface(safeAreaInsets: EdgeInsets) -> some View {
        GeometryReader { proxy in
            ZStack {
                scrim
                BrowserTransientCardStack(
                    state: state,
                    pageStatus: pageStatus,
                    browser: browser,
                    selectedSpaceID: selectedSpaceID,
                    vocabulary: vocabulary,
                    availableSize: proxy.size,
                    safeAreaInsets: safeAreaInsets,
                    actions: actions,
                    stage: stage,
                    webContent: webContent,
                    linkMenuAnchor: linkMenuAnchor
                )
            }
            .coordinateSpace(name: BrowserTransientMotion.coordinateSpaceName)
        }
    }

    /// The ground the card floats on, as the stage draws it.
    private var scrim: some View {
        stage.scrim(
            BrowserTransientStageScrim(
                opacity: state.scrimOpacity,
                allowsDismissal: state.arrangement.allowsScrimDismissal,
                insets: state.scrimInsets,
                cornerRadius: state.scrimCornerRadius,
                fadesIn: state.arrangement.fadesScrim,
                reduceMotion: state.reduceMotion,
                dismiss: actions.dismiss
            ))
    }
}

extension BrowserTransientSurface where Stage == BrowserTransientSwiftUIStage {
    /// A surface SwiftUI animates itself.
    init(
        state: BrowserTransientPresentationState,
        pageStatus: BrowserTransientPageStatus,
        browser: BrowserStore,
        selectedSpaceID: UUID,
        vocabulary: BrowserTransientOverlayVocabulary,
        actions: BrowserTransientCardActions,
        @ViewBuilder webContent: @escaping () -> WebContent,
        @ViewBuilder linkMenuAnchor: @escaping (BrowserPeekLinkMenuPresentation) -> LinkMenuAnchor
    ) {
        self.init(
            state: state, pageStatus: pageStatus, browser: browser, selectedSpaceID: selectedSpaceID,
            vocabulary: vocabulary, actions: actions, stage: BrowserTransientSwiftUIStage(), webContent: webContent,
            linkMenuAnchor: linkMenuAnchor)
    }
}

extension BrowserTransientSurface where LinkMenuAnchor == EmptyView {
    /// A surface whose card has no link menu, on `stage`.
    init(
        state: BrowserTransientPresentationState,
        pageStatus: BrowserTransientPageStatus,
        browser: BrowserStore,
        selectedSpaceID: UUID,
        vocabulary: BrowserTransientOverlayVocabulary,
        actions: BrowserTransientCardActions,
        stage: Stage,
        @ViewBuilder webContent: @escaping () -> WebContent
    ) {
        self.init(
            state: state, pageStatus: pageStatus, browser: browser, selectedSpaceID: selectedSpaceID,
            vocabulary: vocabulary, actions: actions, stage: stage, webContent: webContent,
            linkMenuAnchor: { _ in EmptyView() })
    }
}
