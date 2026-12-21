import Foundation

/// The fields that can change download membership, grouping, search results,
/// text, or available actions. Progress is intentionally row-local and does
/// not require asking the core again.
struct BrowserUtilityDownloadPreparationIdentity: Equatable, Sendable {
    let id: UUID
    let profileID: UUID
    let createdAt: Date
    let sourceHost: String?
    let filename: String
    let destination: String?
    let phase: DownloadPhase
    let message: String?
    let risk: DownloadRiskAssessment?

    init(_ item: DownloadState) {
        id = item.id
        profileID = item.profileID
        createdAt = item.createdAt
        sourceHost = item.sourceHost
        filename = item.filename
        destination = item.destination
        phase = item.phase
        message = item.message
        risk = item.risk
    }
}

/// Which of a Space's lists a request shows: its view, filter and search.
/// A list's rows change in place as what it lists changes, but another
/// list's rows never turn into its own: each list is drawn afresh, so a long
/// one never measures every row it gains on its way in.
struct BrowserUtilityListing: Hashable, Sendable {
    let surface: BrowserUtilitySurface
    let chips: [LibraryChip]
    let filter: UtilityFilter
    let searchText: String
}

/// What a utility list asks the core for, and the Space's contents the answer
/// depends on, so the list asks again whenever one of them changes.
struct BrowserUtilityListRequest: Equatable, Sendable {
    let surface: BrowserUtilitySurface
    let assignment: BrowserSpaceRuntimeAssignment
    let searchText: String
    let chips: [LibraryChip]
    let filter: UtilityFilter
    /// A locked Space's list never asks the core for rows, so no title or
    /// address the lock withholds is ever read into the list.
    let isUnlocked: Bool
    private let archiveRevision: UInt64
    private let historyRevisions: [SpaceHistoryRevision]
    private let downloadPreparationIdentities: [BrowserUtilityDownloadPreparationIdentity]

    @MainActor
    init(
        surface: BrowserUtilitySurface,
        space: SpaceModel,
        downloads: [DownloadState],
        searchText: String,
        filter: UtilityFilter,
        chips: [LibraryChip] = [],
        isUnlocked: Bool = true
    ) {
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        self.surface = surface
        self.assignment = assignment
        self.searchText = searchText
        self.chips = chips
        self.filter = filter
        self.isUnlocked = isUnlocked
        archiveRevision = isUnlocked && surface.reads(.archive) ? space.archive.revision : 0
        historyRevisions = isUnlocked && surface.reads(.history) ? space.groupHistoryRevisions : []
        let listed = isUnlocked && surface.reads(.downloads) ? downloads : []
        downloadPreparationIdentities = listed.filter { $0.profileID == assignment.profileID }.map(
            BrowserUtilityDownloadPreparationIdentity.init)
    }

    /// Whether rows prepared for `other` may stand in for this request's
    /// while its own are prepared: both list the same Space, so another of
    /// its lists can show for a moment, but never another Space's rows.
    func hasSamePresentationOwnership(
        as other: BrowserUtilityListRequest
    ) -> Bool {
        assignment == other.assignment
    }

    /// Which of its Space's lists this request shows.
    var listing: BrowserUtilityListing {
        BrowserUtilityListing(surface: surface, chips: chips, filter: filter, searchText: searchText)
    }

    /// Whether `other` shows the same view of the same Space under the same
    /// filter, whatever it searches for.
    func showsSameView(as other: BrowserUtilityListRequest) -> Bool {
        assignment == other.assignment && surface == other.surface && filter == other.filter && chips == other.chips
    }
}
