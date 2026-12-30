import AppIntents

/// A Space of the person's own session that shortcuts may show, as the
/// core's `AutomationSpaces` answers it: its name, and whether it is locked.
struct BrowserSpaceEntity: AppEntity {
    // MARK: - Static Variables

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Space"
    static let defaultQuery = BrowserSpaceQuery()

    // MARK: - Variables

    let id: UUID
    @Property(title: "Name") var name: String
    @Property(title: "Locked") var isLocked: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)", image: isLocked ? DisplayRepresentation.Image(systemName: "lock.fill") : nil)
    }

    // MARK: - Initializers

    init(_ space: AutomationSpace) {
        id = space.spaceID
        name = space.name
        isLocked = space.isLocked
    }
}

/// Finds the Spaces shortcuts may show: by identity, by words in their
/// names, and every one, in the session's order, to choose from.
struct BrowserSpaceQuery: EntityStringQuery {
    // MARK: - Variables

    @Dependency private var automation: BrowserAutomation

    // MARK: - Actions - Queries

    @MainActor
    func entities(for identifiers: [BrowserSpaceEntity.ID]) async throws -> [BrowserSpaceEntity] {
        let wanted = Set(identifiers)
        return try await automation.spaces().filter { wanted.contains($0.spaceID) }.map(BrowserSpaceEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [BrowserSpaceEntity] {
        try await automation.spaces().filter { $0.name.localizedStandardContains(string) }.map(BrowserSpaceEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [BrowserSpaceEntity] {
        try await automation.spaces().map(BrowserSpaceEntity.init)
    }
}
