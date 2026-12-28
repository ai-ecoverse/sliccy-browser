import SwiftUI

struct BrowserPageLoadingPresentation: NSViewRepresentable {
    // MARK: - Variables

    let page: BrowserPage
    let revealsWebContent: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.browserPagePresentation) private var presentation
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.spaceChromeAccent) private var spaceAccent

    private var phase: BrowserPageLoadingCoverView.Phase {
        guard presentation != .hidden, page.live.failure == nil, page.webContentFailureMessage == nil
        else { return .idle }
        if revealsWebContent { return .painted }
        // The pending destination bridges the gap before the engine reports
        // loading. A committed document keeps the cover until it paints.
        if page.live.isLoading || page.live.pendingNavigationURL != nil || page.committedNavigationCount > 0 {
            return .waiting
        }
        return .idle
    }

    private var openingLabel: String {
        guard let host = page.live.displayURL?.host(), !host.isEmpty else {
            return String(localized: "Opening page…", comment: "Initial status while a web page begins navigating.")
        }
        return String(
            localized: "Opening \(host)…",
            comment: "Initial page loading status; the value is the destination host."
        )
    }

    // MARK: - Actions - Presentation

    func makeNSView(context: Context) -> BrowserPageLoadingCoverView {
        BrowserPageLoadingCoverView()
    }

    func updateNSView(_ view: BrowserPageLoadingCoverView, context: Context) {
        let accent = spaceAccent ?? CrestBrandTheme.accent(colorScheme)
        let shimmer =
            colorScheme == .dark
            ? accent.opacity(DesignOpacity.pageLoadingShimmerDark)
            : CrestBrandPalette.paper.mix(with: accent, by: DesignOpacity.pageLoadingShimmerLightTint, in: .device)
                .opacity(DesignOpacity.pageLoadingShimmerLight)
        let phase = phase
        let appearance = BrowserPageLoadingCoverView.Appearance(
            canvas: CrestBrandTheme.canvas.resolve(in: context.environment).cgColor,
            shimmer: shimmer.resolve(in: context.environment).cgColor,
            accent: accent.resolve(in: context.environment).cgColor,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency
        )
        let progress = BrowserPageSurfacePresentation.loadingProgress(
            estimatedProgress: phase == .waiting ? page.estimatedProgress : 0,
            isNavigating: phase == .waiting
        )
        view.present(phase, loadID: page.corePage.id, appearance: appearance, progress: progress)
        view.setLoadingAccessibilityLabel(phase == .waiting ? openingLabel : nil)
    }

    static func dismantleNSView(_ view: BrowserPageLoadingCoverView, coordinator: Void) {
        view.reset()
    }
}
