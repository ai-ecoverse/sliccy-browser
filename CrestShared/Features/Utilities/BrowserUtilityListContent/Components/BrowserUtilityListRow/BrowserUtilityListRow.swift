import SwiftUI

struct BrowserUtilityListRow: View {
    let item: BrowserUtilityListItem
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    @Environment(\.browserFavicons) private var favicons

    var body: some View {
        // List can gather row identities without resolving every row's branch.
        // Archive and history rows share one structural view tree so recycling
        // or switching All <-> History <-> Archive updates labels in place
        // without tearing down and recreating 24 row subtrees.
        VStack(alignment: .leading, spacing: 0) {
            if case .download(let row) = item {
                BrowserUtilityDownloadRow(
                    row: row,
                    assignment: assignment,
                    actions: actions
                )
                .modifier(BrowserArchiveRestoreMenu(item: item, assignment: assignment, actions: actions))
            } else if let page = PageRowItem(item) {
                pageRow(for: page)
            }
        }
        .crestHoverSurface(
            cornerRadius: BrowserSidebarMetrics.layerCornerRadius()
        )
    }

    private enum PageRowItem {
        case archive(ArchivedTabState)
        case history(HistoryEntryState)

        init?(_ item: BrowserUtilityListItem) {
            switch item {
            case .archive(let archived, _, _, _): self = .archive(archived)
            case .history(let entry): self = .history(entry)
            case .download: return nil
            }
        }
    }

    private func pageRow(for page: PageRowItem) -> some View {
        let title: String
        let subtitle: Text
        let favicon: BrowserTabFaviconSubject
        let trailingSymbol: String
        let trailingStyle: AnyShapeStyle
        let accessibilityLabel: String
        let accessibilityID: String
        switch page {
        case .archive(let archived):
            title = archived.tab.shownTitle
            if case .archive(_, _, let history?, _) = item {
                subtitle = Text("\(Text(archived.reason.title)) · \(historySubtitle(history))")
            } else {
                subtitle = archiveSubtitle(archived)
            }
            favicon = BrowserTabFaviconSubject(
                tab: archived.tab,
                image: favicons?.icon(of: archived.tab.id)
            )
            trailingSymbol = "arrow.uturn.backward"
            trailingStyle = AnyShapeStyle(.secondary)
            if case .archive(_, _, .some, _) = item {
                accessibilityLabel = String(localized: "Restore \(archived.tab.shownTitle), also in History")
            } else {
                accessibilityLabel = String(localized: "Restore \(archived.tab.shownTitle)")
            }
            accessibilityID = BrowserTabAccessibilityID.archivedRow(archived.tab.id)
        case .history(let entry):
            title = entry.title
            subtitle = historySubtitle(entry)
            favicon = BrowserTabFaviconSubject(visit: entry)
            trailingSymbol = "arrow.up.forward"
            trailingStyle = AnyShapeStyle(.tertiary)
            accessibilityLabel = String(localized: "Open \(entry.title)")
            accessibilityID = BrowserUtilityAccessibilityID.historyRow(entry.id)
        }
        return Button {
            switch page {
            case .archive(let archived):
                actions.restoreArchivedTab(archived.tab.id, assignment)
            case .history(let entry):
                actions.openHistoryEntry(entry, assignment)
            }
        } label: {
            BrowserUtilityListRowLabel(
                title: title,
                subtitle: subtitle
            ) {
                TabFaviconView(
                    subject: favicon,
                    profileID: assignment.profileID
                )
                .browserLibraryBadge(item)
            } trailing: {
                Image(systemName: trailingSymbol)
                    .foregroundStyle(trailingStyle)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
        .modifier(BrowserArchiveRestoreMenu(item: item, assignment: assignment, actions: actions))
    }

    /// Why the tab was archived, in the row's own ink so it reads on every
    /// Space's colors, after a mark in the reason's tone.
    private func archiveSubtitle(_ archived: ArchivedTabState) -> Text {
        let mark = Image(systemName: archived.reason.symbol)
        let icon = CrestStatusTone(archived.reason.tone).map { Text(mark).foregroundStyle($0.color) } ?? Text(mark)
        let status = Text(archived.reason.title)
        if let rawURL = archived.tab.url, let host = Self.fastHost(of: rawURL) {
            return Text("\(icon) \(status) · \(host)")
        }
        return Text("\(icon) \(status)")
    }

    private func historySubtitle(_ entry: HistoryEntryState) -> Text {
        let host = Self.fastHost(of: entry.url) ?? entry.url
        guard entry.visitCount > 1 else { return Text(verbatim: host) }
        // A resolved string, so a host such as www.example.com reads as text
        // rather than a link the way a Markdown resource would draw it.
        return Text(
            String(
                localized: BrowserUtilityPresentation.historyVisits(
                    host: host,
                    count: entry.visitCount
                )
            )
        )
    }

    /// Extracts the host of a standard `http(s)` URL without constructing a
    /// `Foundation.URL` on every row render, falling back for uncommon forms.
    private static func fastHost(of rawURL: String) -> String? {
        let utf8 = rawURL.utf8
        guard let colon = utf8.firstIndex(of: UInt8(ascii: ":")) else {
            return URL(string: rawURL)?.host()
        }
        let afterColon = utf8.index(after: colon)
        guard afterColon < utf8.endIndex, utf8[afterColon] == UInt8(ascii: "/") else {
            return URL(string: rawURL)?.host()
        }
        let afterFirstSlash = utf8.index(after: afterColon)
        guard afterFirstSlash < utf8.endIndex, utf8[afterFirstSlash] == UInt8(ascii: "/") else {
            return URL(string: rawURL)?.host()
        }
        let hostStart = utf8.index(after: afterFirstSlash)
        guard hostStart < utf8.endIndex, utf8[hostStart] != UInt8(ascii: "[") else {
            return URL(string: rawURL)?.host()
        }
        var cursor = hostStart
        while cursor < utf8.endIndex {
            let byte = utf8[cursor]
            if byte == UInt8(ascii: "/") || byte == UInt8(ascii: "?") || byte == UInt8(ascii: "#") {
                break
            }
            if byte == UInt8(ascii: "@") || byte == UInt8(ascii: "%") || byte >= 0x80 {
                return URL(string: rawURL)?.host()
            }
            if byte == UInt8(ascii: ":") {
                break
            }
            cursor = utf8.index(after: cursor)
        }
        guard cursor > hostStart else { return nil }
        return String(rawURL[hostStart..<cursor])
    }

}

extension BrowserUtilityListRow: @MainActor Equatable {
    static func == (lhs: BrowserUtilityListRow, rhs: BrowserUtilityListRow) -> Bool {
        lhs.item == rhs.item && lhs.assignment == rhs.assignment
    }
}

private struct BrowserUtilityDownloadRow: View {
    let row: DownloadRowPresentation
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    private var download: DownloadState { row.download }

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let primaryDestination = row.primaryDestination {
                    Button {
                        actions.openDownload(download.id, primaryDestination, assignment)
                    } label: {
                        label
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .browserDownloadFilePickUp(row, style: .row) {
                        actions.openDownload(download.id, primaryDestination, assignment)
                    }
                } else {
                    label
                        .accessibilityElement(children: .ignore)
                }
            }
            .accessibilityLabel(Text(verbatim: row.accessibilityLabel))
            .accessibilityValue(Text(verbatim: row.accessibilitySummary))

            BrowserDownloadRowAction(row: row, assignment: assignment, actions: actions)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(
            BrowserUtilityAccessibilityID.downloadRow(download.id)
        )
    }

    private var label: some View {
        BrowserDownloadRowLabel(
            row: row,
            picture: BrowserDownloadThumbnail(row: row, style: .row).browserDownloadPickUpPicture()
                .browserLibraryBadge(.download(row))
                // A little larger than a page's icon, the picture stands
                // centred in the same column, so every row's title lines up.
                .frame(width: BrowserUtilityListMetrics.iconSize, height: BrowserUtilityListMetrics.iconSize))
    }
}

/// A download's row as the Library lists it: the file's picture, its name,
/// and where its transfer stands.
struct BrowserDownloadRowLabel<Picture: View>: View {
    let row: DownloadRowPresentation
    let picture: Picture

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        HStack(alignment: .center, spacing: BrowserUtilityListMetrics.iconSpacing) {
            picture
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(row.download.filename)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                details
                    .font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, BrowserUtilityListMetrics.contentInset)
        .padding(.trailing, CrestSpacing.extraSmall)
        .padding(.vertical, CrestSpacing.small)
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            availableWidth = width
        }
    }

    @ViewBuilder
    private var details: some View {
        let primary = line(row.primaryText, needsAttention: row.primaryNeedsAttention)
        if let secondaryText = row.secondaryText {
            let secondary = line(secondaryText, needsAttention: row.secondaryNeedsAttention)
            if row.allowsInlineLayout, !dynamicTypeSize.isAccessibilitySize,
                availableWidth >= DownloadRowPresentation.inlineMinimumWidth
            {
                HStack(spacing: 6) {
                    primary
                    Text("·").foregroundStyle(.tertiary)
                    secondary
                }
                .lineLimit(1)
            } else {
                VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                    primary
                    secondary
                }
            }
        } else {
            primary
        }
    }

    /// One line of the details, shortened where the row is narrow. What went
    /// wrong is read whole, and so is every line at the accessibility sizes.
    private func line(_ text: String, needsAttention: Bool) -> some View {
        Text(verbatim: text)
            .foregroundStyle(needsAttention ? AnyShapeStyle(CrestColor.danger) : AnyShapeStyle(.secondary))
            .lineLimit(needsAttention || dynamicTypeSize.isAccessibilitySize ? nil : 1)
    }
}
