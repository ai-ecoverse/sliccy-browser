import Foundation

enum BrowserUtilityListReconciliation {
    /// `sections` as the core answered them, each download row showing its
    /// download as it is now, so progress moves without asking the core
    /// again, and without the downloads removed since.
    nonisolated static func sections(
        _ sections: [BrowserUtilityListSection],
        surface: BrowserUtilitySurface,
        downloadRows: [DownloadRowPresentation]
    ) -> [BrowserUtilityListSection] {
        guard surface.reads(.downloads), sections.contains(where: \.hasDownloads) else { return sections }

        let liveRows = Dictionary(downloadRows.map { ($0.download.id, $0) }, uniquingKeysWith: { first, _ in first })
        return sections.compactMap { section in
            guard section.hasDownloads else { return section }
            var hasDownloads = false
            let items: [BrowserUtilityListItem] = section.items.compactMap { item in
                // A list that reads more than downloads keeps its other rows
                // as the core answered them.
                guard case .download(let answered) = item else { return item }
                guard let current = liveRows[answered.download.id] else { return nil }
                hasDownloads = true
                return .download(current)
            }
            guard !items.isEmpty else { return nil }
            return BrowserUtilityListSection(
                id: section.id, title: section.title, caption: section.caption,
                items: items, hasDownloads: hasDownloads)
        }
    }
}
