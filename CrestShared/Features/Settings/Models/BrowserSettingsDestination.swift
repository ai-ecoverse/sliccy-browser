import Foundation

typealias BrowserSettingsDestination = SettingsDestination

extension SettingsDestination: Identifiable {
    // MARK: - Variables

    var id: String { name }

    /// Whether this build has no use for the page, whatever the core offers:
    /// Sliccy Browser for Mac has one engine, so none to choose.
    private var isLeftOut: Bool {
        #if SLICCY && os(macOS)
            self == .engines
        #else
            false
        #endif
    }

    // MARK: - Actions - Availability

    @MainActor
    func isProvided(in state: CoreState) -> Bool {
        !isLeftOut && state.settingsCatalog?.offered.contains(self) == true
    }

    /// The native search field matches the core's localized catalog metadata.
    @MainActor
    static func visible(matching searchText: String, locale: Locale, in state: CoreState) -> [SettingsDestination] {
        guard let catalog = state.settingsCatalog else { return [] }
        let listed = (catalog.leading + catalog.trailing).filter { !$0.isLeftOut }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return listed }
        let matches = catalog.offered.filter { $0.matchesSearchQuery(query, locale: locale) }
        return listed.filter { destination in
            matches.contains(destination) || matches.contains { $0.parent == destination }
        }
    }
}
