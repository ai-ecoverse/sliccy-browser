import SwiftUI

/// Lays a `BrowserNavigationHistoryMenuTriggerView` over a history control and
/// keeps it reading the control's current history and actions.
struct BrowserNavigationHistoryMenuTrigger: NSViewRepresentable {
    let anchor: BrowserNavigationHistoryMenuAnchor
    let items: () -> [BrowserNavigationHistoryItem]
    let emptyTitle: LocalizedStringResource
    let choose: (BrowserNavigationHistoryItem) -> Void
    let showFullHistory: () -> Void

    func makeNSView(context: Context) -> BrowserNavigationHistoryMenuTriggerView {
        let view = BrowserNavigationHistoryMenuTriggerView()
        attach(to: view, in: context)
        return view
    }

    func updateNSView(_ nsView: BrowserNavigationHistoryMenuTriggerView, context: Context) {
        attach(to: nsView, in: context)
    }

    private func attach(to view: BrowserNavigationHistoryMenuTriggerView, in context: Context) {
        view.items = items
        view.emptyTitle = emptyTitle
        view.choose = choose
        view.showFullHistory = showFullHistory
        view.windowCommands =
            context.environment.commandKeysActHere ? context.environment.browserWindowCommands : nil
        anchor.view = view
    }
}
