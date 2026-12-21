import AppIntents

/// A tab of the person's own Spaces that shortcuts may use, as the core's
/// `AutomationTabs` answers it: its name, its Space, its address as Super
/// Copy cleans it, and whether it is pinned.
struct BrowserTabEntity: AppEntity {
    // MARK: - Static Variables

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tab"
    static let defaultQuery = BrowserTabQuery()

    // MARK: - Variables

    let id: UUID
    @Property(title: "Title") var title: String
    @Property(title: "Space") var space: String
    @Property(title: "Address") var address: URL?
    @Property(title: "Pinned") var isPinned: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)", subtitle: "\(space)",
            image: isPinned ? DisplayRepresentation.Image(systemName: "pin.fill") : nil)
    }

    // MARK: - Initializers

    /// The entity of `tab`, whose address leaves Crest as `core` copies it.
    @MainActor
    init(_ tab: AutomationTab, core: CrestCore) {
        id = tab.tabID
        title = tab.title
        space = tab.spaceName
        address = tab.url.flatMap(URL.init(string:)).flatMap { core.linkToCopy($0).url }
        isPinned = tab.placement == .pinned
    }

    // MARK: - Actions - Entities

    /// The entities of `tabs`, whose addresses leave Crest as `automation`'s
    /// core copies them.
    @MainActor
    static func entities(_ tabs: [AutomationTab], from automation: BrowserAutomation) async throws -> [Self] {
        let core = try await automation.core()
        return tabs.map { Self($0, core: core) }
    }
}

/// Finds the tabs shortcuts may use: by identity, by words in their titles,
/// Spaces or addresses, and every one, pinned tabs first, to choose from.
struct BrowserTabQuery: EntityStringQuery {
    // MARK: - Variables

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Queries

    @MainActor
    func entities(for identifiers: [BrowserTabEntity.ID]) async throws -> [BrowserTabEntity] {
        let wanted = Set(identifiers)
        return try await tabs().filter { wanted.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [BrowserTabEntity] {
        try await tabs().filter { tab in
            [tab.title, tab.space, tab.address?.absoluteString ?? ""].contains { $0.localizedStandardContains(string) }
        }
    }

    @MainActor
    func suggestedEntities() async throws -> [BrowserTabEntity] {
        let tabs = try await tabs()
        return tabs.filter(\.isPinned) + tabs.filter { !$0.isPinned }
    }

    @MainActor
    private func tabs() async throws -> [BrowserTabEntity] {
        try await BrowserTabEntity.entities(try await automation.tabs(), from: automation)
    }
}
