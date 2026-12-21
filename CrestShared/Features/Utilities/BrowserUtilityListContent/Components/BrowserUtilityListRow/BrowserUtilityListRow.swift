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
            if case .download(let download) = item {
                BrowserUtilityDownloadRow(
                    download: download,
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
    let download: DownloadState
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    @Environment(\.browserFavicons) private var favicons

    var body: some View {
        HStack(spacing: 0) {
            if let primaryDestination {
                Button {
                    perform(.open(download.id, primaryDestination))
                } label: {
                    label
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .browserDownloadFilePickUp(download, style: .row) {
                    perform(.open(download.id, primaryDestination))
                }
                .accessibilityLabel(Text(primaryDestination.title))
                .accessibilityValue(Text(verbatim: accessibilitySummary))
            } else {
                label
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: download.filename))
                    .accessibilityValue(Text(verbatim: accessibilitySummary))
            }

            BrowserDownloadRowAction(
                item: download,
                destinations: actions.downloadDestinations,
                perform: perform
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(
            BrowserUtilityAccessibilityID.downloadRow(download.id)
        )
    }

    private var label: some View {
        BrowserDownloadRowLabel(
            download: download,
            picture: BrowserDownloadThumbnail(download: download, style: .row).browserDownloadPickUpPicture()
                .browserLibraryBadge(.download(download))
                // A little larger than a page's icon, the picture stands
                // centred in the same column, so every row's title lines up.
                .frame(width: BrowserUtilityListMetrics.iconSize, height: BrowserUtilityListMetrics.iconSize))
    }

    private var primaryDestination: BrowserUtilityDownloadDestination? {
        BrowserUtilityDownloadDestination.primary(
            for: download.phase,
            among: actions.downloadDestinations
        )
    }

    private func perform(_ action: BrowserUtilityDownloadAction) {
        actions.performDownloadAction(action, assignment)
    }

    private var accessibilitySummary: String {
        let presentation = BrowserDownloadRowPresentation.resolve(item: download)
        var components = [presentation.statusText.resolvedForSearch()]
        if presentation.showsTransferMetrics {
            components.append(accessibilityTransferMetrics(presentation))
        }
        if let bytesPerSecond = presentation.bytesPerSecond {
            let rate = Int64(bytesPerSecond.rounded()).formatted(
                .byteCount(style: .file)
            )
            components.append(String(localized: "\(rate) per second"))
        }
        if let estimatedTimeRemaining = presentation.estimatedTimeRemaining {
            components.append(
                String(
                    localized: "\(etaLabel(estimatedTimeRemaining)) remaining"
                )
            )
        }
        return components.joined(separator: ", ")
    }

    private func accessibilityTransferMetrics(
        _ presentation: BrowserDownloadRowPresentation
    ) -> String {
        let received = presentation.bytesReceived.formatted(
            .byteCount(style: .file)
        )
        guard let totalBytes = presentation.totalBytes else {
            return String(localized: "\(received) downloaded")
        }
        let total = totalBytes.formatted(.byteCount(style: .file))
        let progress = presentation.progress.formatted(
            .percent.precision(.fractionLength(0))
        )
        return String(
            localized: "\(received) of \(total), \(progress)"
        )
    }

    private func etaLabel(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(
            .units(
                allowed: [.hours, .minutes, .seconds],
                width: .abbreviated,
                maximumUnitCount: 2
            )
        )
    }

}

/// A download's row as the Library lists it: the file's picture, its name,
/// and where its transfer stands.
struct BrowserDownloadRowLabel<Picture: View>: View {
    let download: DownloadState
    let picture: Picture

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var availableWidth: CGFloat = 0

    var body: some View {
        HStack(alignment: .center, spacing: BrowserUtilityListMetrics.iconSpacing) {
            picture
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(download.filename)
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
        let presentation = BrowserDownloadRowPresentation.resolve(item: download)
        switch presentation.layout(
            availableWidth: availableWidth,
            usesAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize
        ) {
        case .singleLine:
            primaryLine(presentation)
        case .inline:
            HStack(spacing: 6) {
                primaryLine(presentation)
                Text("·").foregroundStyle(.tertiary)
                secondaryLine(presentation)
            }
            .lineLimit(1)
        case .stacked:
            VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                primaryLine(presentation)
                secondaryLine(presentation)
            }
        }
    }

    private func primaryLine(
        _ presentation: BrowserDownloadRowPresentation
    ) -> Text {
        guard presentation.showsTransferMetrics else {
            return styledStatus(presentation)
        }
        guard let totalBytes = presentation.totalBytes else {
            return Text(
                "\(presentation.bytesReceived, format: .byteCount(style: .file)) downloaded"
            )
            .foregroundStyle(.secondary)
        }
        return Text(
            "\(presentation.bytesReceived, format: .byteCount(style: .file)) of \(totalBytes, format: .byteCount(style: .file)) · \(presentation.progress, format: .percent.precision(.fractionLength(0)))"
        )
        .foregroundStyle(.secondary)
    }

    private func secondaryLine(
        _ presentation: BrowserDownloadRowPresentation
    ) -> Text {
        if let bytesPerSecond = presentation.bytesPerSecond {
            if let estimatedTimeRemaining = presentation.estimatedTimeRemaining {
                return Text(
                    "\(Int64(bytesPerSecond.rounded()), format: .byteCount(style: .file))/s · \(etaLabel(estimatedTimeRemaining)) remaining"
                )
                .foregroundStyle(.secondary)
            }
            return Text(
                "\(Int64(bytesPerSecond.rounded()), format: .byteCount(style: .file))/s"
            )
            .foregroundStyle(.secondary)
        }
        if let estimatedTimeRemaining = presentation.estimatedTimeRemaining {
            return Text(
                "\(etaLabel(estimatedTimeRemaining)) remaining"
            )
            .foregroundStyle(.secondary)
        }
        return styledStatus(presentation)
    }

    private func styledStatus(
        _ presentation: BrowserDownloadRowPresentation
    ) -> Text {
        if presentation.statusNeedsAttention {
            return presentation.statusText.view.foregroundStyle(CrestColor.danger)
        }
        return presentation.statusText.view.foregroundStyle(.secondary)
    }

    private func etaLabel(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(
            .units(
                allowed: [.hours, .minutes, .seconds],
                width: .abbreviated,
                maximumUnitCount: 2
            )
        )
    }
}
