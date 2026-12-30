import SwiftUI

/// Something a tab's status mark does: the action of a mark's button, or one
/// item of its menu. The core names what a mark offers; an agent's are the
/// Mac's own. Each has a symbol, so every menu item has an icon.
@MainActor
struct BrowserTabStatusAction {
    // MARK: - Static Variables

    static let showPeek = Self(
        title: LocalizedStringResource("Show Peek", comment: "Selects a tab to reveal its open Peek."),
        symbol: "eye.fill", role: nil
    ) { tab in { tab.showPeek() } }
    #if os(macOS)
        static let stopAgent = Self(
            title: LocalizedStringResource(
                "Stop Agent in This Tab", comment: "Stops the agent using a tab from using it."),
            symbol: "hand.raised", role: .destructive
        ) { tab in { tab.stopAgent() } }

        static let disconnectAgent = Self(
            title: LocalizedStringResource(
                "Disconnect Agent", comment: "Disconnects the agent using a tab from Crest."),
            symbol: "xmark.circle", role: .destructive
        ) { tab in { tab.disconnectAgent() } }
    #endif

    // MARK: - Variables

    let title: LocalizedStringResource
    let symbol: String
    let role: ButtonRole?

    /// What the action does to the tab now, or nil while it cannot act on it.
    private let performance: @MainActor (BrowserTabStatusSource) -> BrowserTabStatusSource.Performance?

    // MARK: - Initializers

    init(_ action: TabStatusAction) {
        self.init(title: action.title, symbol: action.symbol, role: action.isDestructive ? .destructive : nil) {
            action.visit(with: $0)
        }
    }

    private init(
        title: LocalizedStringResource, symbol: String, role: ButtonRole?,
        performance: @escaping @MainActor (BrowserTabStatusSource) -> BrowserTabStatusSource.Performance?
    ) {
        self.title = title
        self.symbol = symbol
        self.role = role
        self.performance = performance
    }

    // MARK: - Actions - Running

    /// Whether the action can act on the tab now. An action that cannot is
    /// left out of its mark.
    func isAvailable(_ tab: BrowserTabStatusSource) -> Bool {
        performance(tab) != nil
    }

    /// Does the action for the tab, while the row or tile drawing its mark may
    /// act and the action still can.
    func run(on tab: BrowserTabStatusSource) {
        guard tab.canAct() else { return }
        performance(tab)?()
    }
}
