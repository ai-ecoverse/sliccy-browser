import Foundation

/// What a utility list shows once the core has answered for it: its
/// sections, or why it is empty, and when time alone changes it.
struct BrowserUtilityListAnswer: Sendable {
    // MARK: - Variables

    let selection: LibrarySelection?
    let websites: [String]
    let sections: [BrowserUtilityListSection]
    /// Why the list is empty, when it lists nothing.
    let empty: UtilityListEmpty?
    /// The next moment the list changes with time alone, such as at
    /// midnight, when its headings move a day.
    let refreshesAt: Date?

    // MARK: - Initializers

    /// The answer the core gave.
    init(_ answer: UtilityListAnswer) {
        switch answer {
        case .utilityListEmpty(let empty):
            selection = nil
            websites = empty.websites
            sections = []
            self.empty = empty
            refreshesAt = empty.refreshesAt
        case .utilityListSections(let listed):
            selection = listed.selection
            websites = listed.websites
            sections = listed.sections.map(BrowserUtilityListSection.init)
            empty = nil
            refreshesAt = listed.refreshesAt
        }
    }

    /// The list of a Space whose contents are withheld, which says only what
    /// `surface` lists.
    private init(withholding surface: BrowserUtilitySurface) {
        selection = nil
        websites = []
        sections = []
        empty = UtilityListEmpty(
            surface: surface.core, filter: .everything, refreshesAt: nil, symbol: surface.systemImage,
            title: String(localized: surface.core.emptyTitle),
            description: String(localized: surface.core.emptyDescription), websites: [])
        refreshesAt = nil
    }

    // MARK: - Actions - Loading

    /// Asks `core` what `request` lists in workspace `workspaceID`, against
    /// the person's calendar now. The core answers from any thread and holds
    /// its lock only while it reads the Space, so a list asks from a
    /// background task and never holds up the main thread.
    static func load(
        _ request: BrowserUtilityListRequest, workspaceID: UUID, from core: CrestCore
    ) -> BrowserUtilityListAnswer {
        guard request.isUnlocked else { return BrowserUtilityListAnswer(withholding: request.surface) }
        let now = Date()
        let calendar = Calendar.autoupdatingCurrent
        let midnight = calendar.startOfDay(for: now)
        // The calendar's next day, which a daylight saving change makes 23 or 25 hours away.
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86_400)
        let query = UtilityList(
            workspaceID: workspaceID, spaceID: request.assignment.spaceID, surface: request.surface.core,
            filter: request.filter, searchText: request.searchText, now: now,
            localMidnight: midnight, nextLocalMidnight: nextMidnight,
            utcOffsetMinutes: calendar.timeZone.secondsFromGMT(for: now) / 60, chips: request.chips)
        // A Space the workspace no longer holds lists nothing.
        guard let answer = try? core.query(query) else { return BrowserUtilityListAnswer(withholding: request.surface) }
        return BrowserUtilityListAnswer(answer)
    }
}
