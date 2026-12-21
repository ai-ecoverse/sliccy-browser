import Foundation

/// A utility list a Space shows: its archive, its history, its downloads, or
/// its Library, which lists all three on one timeline. The core's
/// `UtilitySurface` gives its words, symbol and filters and answers what it
/// lists. This adds what only the Apple apps draw. A surface's name is its
/// stable identity.
struct BrowserUtilitySurface: Hashable, Identifiable, Sendable {
    // MARK: - Variables

    static let archive = BrowserUtilitySurface(core: .archive)
    static let history = BrowserUtilitySurface(core: .history)
    static let downloads = BrowserUtilitySurface(core: .downloads)

    /// Everything the Space keeps on one timeline: its archive, its history
    /// and its downloads.
    static let library = BrowserUtilitySurface(
        core: .library,
        sources: [archive, history, downloads]
    )

    /// The lists the switcher offers on their own, in its order.
    static let all = [archive, history, downloads]

    /// The Library and then its lists, in the order its picker offers them,
    /// as the core ranks them.
    static let libraryViews = [library, archive, history, downloads].sorted {
        $0.core.libraryViewRank < $1.core.libraryViewRank
    }

    /// The core's surface, which answers what the list shows.
    let core: UtilitySurface

    /// The other surfaces whose items this one lists, besides any of its own.
    private let sources: [BrowserUtilitySurface]

    var id: String { name }
    var name: String { core.name }
    var title: LocalizedStringResource { core.title }
    var systemImage: String { core.symbol }
    var searchPrompt: LocalizedStringResource { core.searchPrompt }
    /// What the Library's picker calls this view: "All" for the Library
    /// itself, beside its lists.
    var libraryViewTitle: LocalizedStringResource { core.libraryViewTitle }
    var filterLabel: LocalizedStringResource { core.filterLabel }

    /// The filters the surface's menu offers, everything first.
    var filters: [UtilityFilter] { core.filters }

    /// The filter menu also offers to clear the Space's history.
    var clearsHistory: Bool { core.clearsHistory }

    /// Whether the surface gathers the other lists, so its rows mark which
    /// kind of record each is.
    var mixesRecords: Bool { core.gathersLists }

    // MARK: - Initializers

    private init(core: UtilitySurface, sources: [BrowserUtilitySurface] = []) {
        self.core = core
        self.sources = sources
    }

    // MARK: - Actions - Lookup

    /// Whether this surface lists `list`'s items: its own, or a source's.
    func reads(_ list: BrowserUtilitySurface) -> Bool {
        self == list || sources.contains(list)
    }

    // MARK: - Actions - Presentation

    /// The prompt of a search that names the Space it searches, beside that
    /// Space's crest, in the core's words.
    func searchPrompt(in spaceName: String) -> String {
        String(format: String(localized: core.spaceSearchPromptFormat), locale: .current, spaceName)
    }

    /// `filter` when this surface offers it, and otherwise the filter that
    /// shows everything, as the core reads it.
    func offered(_ filter: UtilityFilter) -> UtilityFilter {
        filters.contains(filter) ? filter : .everything
    }

    // MARK: - Actions - Equality

    static func == (lhs: BrowserUtilitySurface, rhs: BrowserUtilitySurface) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
