import SwiftUI

enum BrowserUtilityListItem: Identifiable, Equatable, Sendable {
    /// An archived tab, and the latest visit to its page with the records of
    /// every visit that joined it in All.
    case archive(ArchivedTabState, SyncedTabRestore?, HistoryEntryState? = nil, [LibraryRecord] = [])
    case history(HistoryEntryState)
    case download(DownloadRowPresentation)

    var id: BrowserUtilityListItemID {
        switch self {
        case .archive(let item, _, _, _): .archive(item.tab.id)
        case .history(let item): .history(item.id)
        case .download(let row): .download(row.download.id)
        }
    }

    var isDownload: Bool {
        if case .download = self { true } else { false }
    }

    var isActivelyDownloading: Bool {
        if case .download(let row) = self {
            row.download.phase == .downloading
        } else {
            false
        }
    }

    // MARK: - Initializers

    /// The item a row of the core's answer lists.
    init(_ row: UtilityListRow) {
        switch row {
        case .archiveUtilityRow(let row): self = .archive(row.archivedTab, row.restoreGroup, row.history, row.visits)
        case .historyUtilityRow(let row): self = .history(row.historyEntry)
        case .downloadUtilityRow(let row): self = .download(row.presentation)
        }
    }
}

enum BrowserUtilityListItemID: Hashable, Sendable {
    case archive(UUID)
    case history(UUID)
    case download(UUID)
}

/// A timeline section as the core heads it: its running head, the date set
/// beside it, and the items it holds, newest first.
struct BrowserUtilityListSection: Identifiable, Sendable {
    let id: String
    let title: String
    let caption: String
    let items: [BrowserUtilityListItem]
    /// Precomputed flag so download reconciliation skips pure-history sections
    /// in O(1) without scanning or copying thousands of history items.
    let hasDownloads: Bool

    init(id: String, title: String, caption: String, items: [BrowserUtilityListItem], hasDownloads: Bool? = nil) {
        self.id = id
        self.title = title
        self.caption = caption
        self.items = items
        self.hasDownloads = hasDownloads ?? items.contains(where: \.isDownload)
    }

    /// The section the core's answer gives.
    init(_ section: UtilityListSection) {
        var hasDownloads = false
        let items: [BrowserUtilityListItem] = section.rows.map { row in
            let item = BrowserUtilityListItem(row)
            if item.isDownload { hasDownloads = true }
            return item
        }
        self.init(
            id: section.id, title: section.title, caption: section.caption,
            items: items, hasDownloads: hasDownloads
        )
    }
}

/// Slices a multi-section utility list to at most `limit` items so switching
/// between long histories builds only the initial visible window on the first
/// frame and expands seamlessly as the user scrolls deeper.
enum BrowserUtilityListWindow {
    static let initialLimit = 200
    static let pageSize = 300

    static func slice(
        _ sections: [BrowserUtilityListSection],
        limit: Int
    ) -> (sections: [BrowserUtilityListSection], hasMore: Bool) {
        guard limit != Int.max else { return (sections, false) }
        var remaining = max(0, limit)
        var sliced: [BrowserUtilityListSection] = []
        sliced.reserveCapacity(min(sections.count, 16))
        for (index, section) in sections.enumerated() {
            guard remaining > 0 else {
                let hasRemainingItems = sections[index...].contains { !$0.items.isEmpty }
                return (sliced, hasRemainingItems)
            }
            if section.items.count <= remaining {
                sliced.append(section)
                remaining -= section.items.count
            } else {
                sliced.append(
                    BrowserUtilityListSection(
                        id: section.id,
                        title: section.title,
                        caption: section.caption,
                        items: Array(section.items.prefix(remaining)),
                        hasDownloads: section.hasDownloads
                    )
                )
                return (sliced, true)
            }
        }
        return (sliced, false)
    }
}

/// Compact O(sections) index mapping a sectioned utility list onto a continuous
/// vertical timeline without copying or flattening thousands of items.
struct BrowserUtilityListTimeline {
    struct SectionSpan {
        let sectionIndex: Int
        let startIndex: Int
        let itemCount: Int
        let startY: CGFloat
        let itemsStartY: CGFloat
        let endY: CGFloat

        var endIndex: Int { startIndex + 1 + itemCount }
    }

    enum Entry: Equatable {
        case heading(title: String, caption: String)
        case item(BrowserUtilityListItem)
    }

    struct ResolvedEntry: Equatable {
        let y: CGFloat
        let height: CGFloat
        let entry: Entry
    }

    let sections: [BrowserUtilityListSection]
    let spans: [SectionSpan]
    let totalCount: Int
    let totalHeight: CGFloat
    let headingHeight: CGFloat
    let rowHeight: CGFloat

    init(sections: [BrowserUtilityListSection], headingHeight: CGFloat, rowHeight: CGFloat) {
        self.sections = sections
        self.headingHeight = headingHeight
        self.rowHeight = rowHeight
        var spans: [SectionSpan] = []
        spans.reserveCapacity(sections.count)
        var y: CGFloat = 0
        var flatIndex = 0
        for (sectionIndex, section) in sections.enumerated() {
            let startY = y
            let itemsStartY = startY + headingHeight
            let endY = itemsStartY + CGFloat(section.items.count) * rowHeight
            spans.append(
                SectionSpan(
                    sectionIndex: sectionIndex,
                    startIndex: flatIndex,
                    itemCount: section.items.count,
                    startY: startY,
                    itemsStartY: itemsStartY,
                    endY: endY
                )
            )
            y = endY
            flatIndex += 1 + section.items.count
        }
        self.spans = spans
        self.totalCount = flatIndex
        self.totalHeight = y
    }

    /// The first flat index intersecting `y`, found in O(log sections).
    func firstIndex(at y: CGFloat) -> Int {
        guard !spans.isEmpty, y > 0 else { return 0 }
        var low = 0
        var high = spans.count - 1
        while low < high {
            let mid = low + (high - low) / 2
            if spans[mid].endY <= y {
                low = mid + 1
            } else {
                high = mid
            }
        }
        let span = spans[low]
        if y < span.itemsStartY {
            return span.startIndex
        }
        let itemOffset = min(span.itemCount, max(0, Int((y - span.itemsStartY) / rowHeight)))
        return min(totalCount, span.startIndex + 1 + itemOffset)
    }

    /// Resolves the geometry and content for `flatIndex` in O(log sections).
    func entry(at flatIndex: Int) -> ResolvedEntry? {
        guard flatIndex >= 0, flatIndex < totalCount, !spans.isEmpty else { return nil }
        var low = 0
        var high = spans.count - 1
        while low < high {
            let mid = low + (high - low) / 2
            if spans[mid].endIndex <= flatIndex {
                low = mid + 1
            } else {
                high = mid
            }
        }
        let span = spans[low]
        let section = sections[span.sectionIndex]
        if flatIndex == span.startIndex {
            return ResolvedEntry(
                y: span.startY,
                height: headingHeight,
                entry: .heading(title: section.title, caption: section.caption)
            )
        }
        let itemOffset = flatIndex - span.startIndex - 1
        guard itemOffset >= 0, itemOffset < section.items.count else { return nil }
        return ResolvedEntry(
            y: span.itemsStartY + CGFloat(itemOffset) * rowHeight,
            height: rowHeight,
            entry: .item(section.items[itemOffset])
        )
    }
}

extension EnvironmentValues {
    /// The images the tabs a utility list shows wear, which the list's host
    /// reads from the core's read model.
    @Entry var browserFavicons: FaviconAssets? = nil
}
