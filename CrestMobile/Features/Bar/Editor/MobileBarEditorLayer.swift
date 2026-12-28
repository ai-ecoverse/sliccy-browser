import SwiftUI

/// The bar's editor over the page: a veil, and the panel beside the bar.
///
/// It lies under the bar, which lets every touch through while it is edited,
/// so a touch on the bar, on the panel or on the page all come here.
struct MobileBarEditorLayer: View {
    // MARK: - Static Variables

    private static let veilOpacity = 0.46
    /// The room between the bar's glass and the panel's.
    private static let panelGap: CGFloat = 14

    // MARK: - Variables

    let bar: MobileBarModel
    let edge: BarEdge
    /// Whether the bar belongs to a narrow window rather than to a phone.
    let isWindow: Bool
    /// Whether the window stands upright, by the window's own size: this layer
    /// can be measured on its side for a moment while a page comes up.
    let isUpright: Bool
    /// The room the bar takes at its edge, which the editor keeps clear of.
    let barRoom: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.customizeLayout) private var customizeLayout
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileBrowserIsOnClosedDisplay) private var isOnClosedDisplay
    @Environment(\.scenePhase) private var scenePhase

    // MARK: - Actions - Drawing

    /// The veil and the panel each come and go in a way of their own, so they
    /// stand here side by side.
    var body: some View {
        veil.transition(.opacity)
        panel.transition(
            reduceMotion
                ? .opacity
                : .scale(scale: CrestMotion.entranceScale, anchor: edge == .top ? .top : .bottom)
                    .combined(with: .opacity))
    }

    private var veil: some View {
        Color.clear
            .onGeometryChange(for: MobileBarStage.self) { [layoutDirection] proxy in
                MobileBarStage(proxy, layoutDirection: layoutDirection)
            } action: {
                bar.editing.stage = $0
            }
            .overlay {
                // The veil keeps off the closed iPhone Duo's column, whose
                // buttons stand on the Space's theme beside the page.
                CrestBrandTheme.canvas
                    .opacity(Self.veilOpacity)
                    .ignoresSafeArea(edges: isOnClosedDisplay ? .vertical : .all)
                Color.clear
                    .contentShape(.rect)
                    .modifier(MobileBarTouches(bar: bar, stage: bar.editing.stage))
                    .ignoresSafeArea()
            }
            .accessibilityHidden(true)
            // What the bar is arranged on has changed, so the editor closes.
            .onChange(of: isUpright) { bar.editing.end() }
            .onChange(of: customizeLayout?.model.browser.selectedSpaceID) { bar.editing.end() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { bar.editing.end() }
            }
            .onDisappear { bar.editing.end() }
            .sensoryFeedback(.impact(weight: .light), trigger: bar.editing.refusals)
            .sensoryFeedback(.impact(weight: .light), trigger: bar.editing.carry?.piece) { _, piece in piece != nil }
    }

    private var panel: some View {
        MobileBarEditorPanel(bar: bar, edge: edge, isWindow: isWindow)
            .modifier(MobileBarTouches(bar: bar, stage: bar.editing.stage))
            .padding(.horizontal, MobileBrowserChromeLayout.compactToolbarHorizontalPadding)
            .padding(
                edge == .top ? .top : .bottom,
                barRoom - MobileBrowserChromeLayout.compactToolbarVerticalPadding + Self.panelGap
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge == .top ? .top : .bottom)
    }
}
