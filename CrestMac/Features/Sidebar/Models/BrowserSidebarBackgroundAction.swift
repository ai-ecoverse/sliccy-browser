import Foundation

/// What the empty sidebar's context menu offers.
struct BrowserSidebarBackgroundAction: Hashable, Identifiable, Sendable {
    // MARK: - Static Variables

    static let editSpace = BrowserSidebarBackgroundAction(
        name: "editSpace", title: "Edit Space…", symbol: "pencil"
    ) { $0.editSpace() }
    static let collapseAllFolders = BrowserSidebarBackgroundAction(
        name: "collapseAllFolders", title: BrowserCommand.collapseAllFolders.title,
        symbol: BrowserCommand.collapseAllFolders.symbol,
        isEnabled: { $0.canCollapseAllFolders() }, animatesSidebar: true, perform: { $0.collapseAllFolders() })
    static let newSpace = BrowserSidebarBackgroundAction(
        name: "newSpace", title: "New Space…", symbol: "plus",
        isOffered: { $0.createSpace != nil }, perform: { $0.createSpace?() })
    static let newSubSpace = BrowserSidebarBackgroundAction(
        name: "newSubSpace", title: "New Sub-Space", symbol: "plus.square.on.square",
        isOffered: { $0.createSpace != nil && $0.createSubSpace != nil }, perform: { $0.createSubSpace?() })
    static let customizeLayout = BrowserSidebarBackgroundAction(
        name: "customizeLayout",
        title: BrowserCommand.customizeLayout.menuTitle ?? BrowserCommand.customizeLayout.title,
        symbol: BrowserCommand.customizeLayout.symbol, isOffered: { $0.layoutCommands != nil },
        isEnabled: { $0.layoutCommands?.canPerform(.customizeLayout) == true }, startsGroup: true,
        perform: { $0.layoutCommands?.perform(.customizeLayout) })

    /// Every action, in menu order.
    static let all: [BrowserSidebarBackgroundAction] = [
        editSpace, collapseAllFolders, newSpace, newSubSpace, customizeLayout,
    ]

    // MARK: - Variables

    let name: String
    let title: LocalizedStringResource
    let symbol: String

    /// Whether what it changes in the sidebar moves with the sidebar's
    /// disclosure motion.
    let animatesSidebar: Bool
    /// Whether a divider stands before the action, which acts on the window
    /// rather than its Space.
    let startsGroup: Bool
    private let offering: @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Bool
    private let enablement: @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Bool
    private let performance: @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Void

    var id: String { name }

    // MARK: - Initializers

    private init(
        name: String, title: LocalizedStringResource, symbol: String,
        isOffered: @escaping @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Bool = { _ in true },
        isEnabled: @escaping @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Bool = { _ in true },
        animatesSidebar: Bool = false, startsGroup: Bool = false,
        perform: @escaping @MainActor @Sendable (BrowserSidebarBackgroundInteractionView) -> Void
    ) {
        self.name = name
        self.title = title
        self.symbol = symbol
        self.animatesSidebar = animatesSidebar
        self.startsGroup = startsGroup
        offering = isOffered
        enablement = isEnabled
        performance = perform
    }

    // MARK: - Actions - Performing

    /// Whether the menu of the sidebar background `view` offers the action.
    @MainActor
    func isOffered(on view: BrowserSidebarBackgroundInteractionView) -> Bool {
        offering(view)
    }

    /// Whether the action can run now through the sidebar background `view`,
    /// asked as the menu opens.
    @MainActor
    func isEnabled(on view: BrowserSidebarBackgroundInteractionView) -> Bool {
        enablement(view)
    }

    /// Performs the action through the sidebar background `view` it was
    /// chosen on.
    @MainActor
    func perform(on view: BrowserSidebarBackgroundInteractionView) {
        performance(view)
    }

    // MARK: - Actions - Identity

    static func == (lhs: BrowserSidebarBackgroundAction, rhs: BrowserSidebarBackgroundAction) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
