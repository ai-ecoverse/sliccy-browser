import AppIntents

/// A tool the page in a tab offers through WebMCP: the name it is run by,
/// what the page says it is and does, the arguments it takes as JSON Schema,
/// and whether the page says it only reads. What the page says is its own.
struct BrowserPageToolEntity: AppEntity {
    // MARK: - Static Variables

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Page Tool"
    static let defaultQuery = BrowserPageToolQuery()

    // MARK: - Variables

    /// The tool's name, which a page registers once at a time.
    let id: String
    @Property(title: "Title") var title: String
    @Property(title: "Description") var summary: String
    @Property(title: "Arguments Schema") var inputSchema: String
    @Property(title: "Read Only") var isReadOnly: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: summary.isEmpty ? nil : "\(summary)")
    }

    // MARK: - Initializers

    init(_ tool: BrowserMacAgents.AutomationPageTool) {
        id = tool.name
        title = tool.title.flatMap { $0.isEmpty ? nil : $0 } ?? tool.name
        summary = tool.description
        inputSchema = tool.inputSchema ?? "{}"
        isReadOnly = tool.isReadOnly
    }

    /// A tool known only by its name, as a shortcut keeps it.
    init(named name: String) {
        id = name
        title = name
        summary = ""
        inputSchema = "{}"
        isReadOnly = false
    }
}

/// Finds the tools the page of the tab a Run Page Tool action names offers,
/// which loads that page when it isn't loaded.
struct BrowserPageToolQuery: EntityQuery {
    // MARK: - Variables

    @Dependency private var automation: BrowserMacAutomation
    @IntentParameterDependency<RunPageToolIntent>(\.$tab) private var running

    // MARK: - Actions - Queries

    @MainActor
    func entities(for identifiers: [BrowserPageToolEntity.ID]) async throws -> [BrowserPageToolEntity] {
        let offered = (try? await tools()) ?? []
        return identifiers.map { name in offered.first { $0.id == name } ?? BrowserPageToolEntity(named: name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [BrowserPageToolEntity] {
        try await tools()
    }

    @MainActor
    private func tools() async throws -> [BrowserPageToolEntity] {
        guard let tab = running?.tab else { return [] }
        return try await automation.agents().automationTools(in: tab.id).map(BrowserPageToolEntity.init)
    }
}
