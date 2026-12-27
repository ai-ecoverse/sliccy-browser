import SwiftUI

/// The widgets, which show only while they have something to show: down a
/// wide side as the sidebar's widget deck, and anywhere else as the front
/// widget's own form, which opens its card. The editor draws the deck, or its
/// front widget, with what it shows now or a sample.
struct BrowserLayoutWidgetsRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    @Environment(\.browserSidebarWidgetRuntime) private var widgetRuntime

    private var model: BrowserRootModel { slot.context.model }
    private var context: BrowserLayoutPieceContext { slot.context }
    private var piece: LayoutPiece { slot.piece }
    private var kind: LayoutPieceKind { slot.piece.kind }
    private var form: BrowserLayoutPieceForm { slot.form }

    private var metrics: BrowserSidebarNavigationControlMetrics {
        BrowserInteractionCapabilities().navigationControlMetrics
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let tabs = BrowserSidebarWidgetTabs(context: context.sidebar, pages: model.pages)
        if form == .column, context.isInEditor {
            BrowserLayoutEditorWidgets(tabs: tabs)
        } else if form == .column {
            if BrowserSidebarWidgetHost.isShown(
                sidebarIsPresented: true, isPrivateBrowsing: model.browser.isPrivateBrowsing)
            {
                BrowserSidebarWidgetHost(
                    capabilities: BrowserSidebarWidgetTabs.capabilities,
                    activateMediaSession: tabs.activate,
                    ownerFaviconData: tabs.faviconData
                )
                .modifier(BrowserSidebarWidgetDeckWheel())
            }
        } else {
            BrowserLayoutWidgetPiece(
                kind: kind, form: form,
                instance: widgetInstance ?? (context.isInEditor ? BrowserLayoutEditorWidgets.sample : nil), tabs: tabs,
                controlSize: metrics.controlSize, spansRows: slot.spansRows)
        }
    }

    /// The widget in front of the deck, which the piece shows across a bar
    /// or down a rail, and which a private window never shows.
    private var widgetInstance: BrowserSidebarWidgetInstance? {
        context.frontWidget(of: kind, in: widgetRuntime)
    }
}
