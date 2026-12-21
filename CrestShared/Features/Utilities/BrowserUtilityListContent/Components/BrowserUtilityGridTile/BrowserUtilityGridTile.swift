import SwiftUI

/// One of the Library's tiles: a page closed into the archive, a visit, or a
/// download, each opening as its row does. A finished file shows itself and
/// drags out to wherever it is dropped.
struct BrowserUtilityGridTile: View {
    // MARK: - Static Variables

    private static let pageIconSize: CGFloat = 32

    // MARK: - Variables

    let item: BrowserUtilityListItem
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    @Environment(\.browserFavicons) private var favicons

    var body: some View {
        switch item {
        case .archive(let archived, _, let visit, _):
            Button {
                actions.restoreArchivedTab(archived.tab.id, assignment)
            } label: {
                BrowserUtilityGridTileLabel(
                    title: archived.tab.shownTitle,
                    subtitle: subtitle(
                        Text(archived.reason.title),
                        at: max(archived.archivedAt, visit?.lastVisitedAt ?? archived.archivedAt))
                ) {
                    favicon(of: archived.tab, size: Self.pageIconSize)
                        .browserLibraryBadge(item, size: BrowserLibraryBadge.tileSize)
                } badge: {
                    favicon(of: archived.tab, size: TabFaviconMetrics.defaultSize)
                }
            }
            .buttonStyle(Self.tileStyle)
            .accessibilityLabel("Restore \(archived.tab.shownTitle)")
            .accessibilityValue(visit == nil ? Text("") : Text(BrowserUtilitySurface.history.title))
            .accessibilityIdentifier(BrowserTabAccessibilityID.archivedRow(archived.tab.id))
            .modifier(BrowserArchiveRestoreMenu(item: item, assignment: assignment, actions: actions))

        case .history(let entry):
            Button {
                actions.openHistoryEntry(entry, assignment)
            } label: {
                BrowserUtilityGridTileLabel(
                    title: entry.title,
                    subtitle: subtitle(Text(verbatim: host(of: entry)), at: entry.lastVisitedAt)
                ) {
                    TabFaviconView(
                        subject: BrowserTabFaviconSubject(visit: entry), profileID: assignment.profileID,
                        size: Self.pageIconSize
                    )
                    .browserLibraryBadge(item, size: BrowserLibraryBadge.tileSize)
                } badge: {
                    TabFaviconView(subject: BrowserTabFaviconSubject(visit: entry), profileID: assignment.profileID)
                }
            }
            .buttonStyle(Self.tileStyle)
            .accessibilityLabel("Open \(entry.title)")
            .accessibilityIdentifier(BrowserUtilityAccessibilityID.historyRow(entry.id))
            .modifier(BrowserArchiveRestoreMenu(item: item, assignment: assignment, actions: actions))

        case .download(let download):
            BrowserUtilityDownloadTile(download: download, assignment: assignment, actions: actions)
                .modifier(BrowserArchiveRestoreMenu(item: item, assignment: assignment, actions: actions))
        }
    }

    /// Tiles lie flat on the sidebar and take its hover and pressed surfaces,
    /// in the corners its layers take from the person's corner setting.
    static var tileStyle: CrestChromeButtonStyle {
        CrestChromeButtonStyle(controlSize: nil, cornerRadius: BrowserSidebarMetrics.layerCornerRadius())
    }

    // MARK: - Actions - Drawing

    private func favicon(of tab: TabState, size: CGFloat) -> some View {
        TabFaviconView(
            subject: BrowserTabFaviconSubject(tab: tab, image: favicons?.icon(of: tab.id)),
            profileID: assignment.profileID,
            size: size
        )
    }

    private func subtitle(_ lead: Text, at date: Date) -> Text {
        Text("\(lead) · \(date.formatted(date: .omitted, time: .shortened))")
    }

    private func host(of entry: HistoryEntryState) -> String {
        URL(string: entry.url)?.host() ?? entry.url
    }
}

/// A download's tile: the file as it looks once finished, its progress while
/// it arrives, and the control that pauses, resumes or retries it.
private struct BrowserUtilityDownloadTile: View {
    let download: DownloadState
    let assignment: BrowserSpaceRuntimeAssignment
    let actions: BrowserUtilityListActions

    var body: some View {
        Group {
            if let primaryDestination {
                Button {
                    actions.performDownloadAction(.open(download.id, primaryDestination), assignment)
                } label: {
                    label
                }
                .buttonStyle(BrowserUtilityGridTile.tileStyle)
                .browserDownloadFilePickUp(download, style: .tile) {
                    actions.performDownloadAction(.open(download.id, primaryDestination), assignment)
                }
                .accessibilityLabel(Text(primaryDestination.title))
                .accessibilityValue(Text(verbatim: download.filename))
            } else {
                label
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: download.filename))
            }
        }
        .overlay(alignment: .topTrailing) {
            if !download.phase.isComplete {
                BrowserDownloadRowAction(
                    item: download,
                    destinations: actions.downloadDestinations,
                    perform: { actions.performDownloadAction($0, assignment) }
                )
                .padding(CrestSpacing.extraSmall)
            }
        }
        .accessibilityIdentifier(BrowserUtilityAccessibilityID.downloadRow(download.id))
    }

    private var label: some View {
        BrowserUtilityGridTileLabel(title: download.filename, subtitle: subtitle) {
            BrowserDownloadThumbnail(download: download, style: .tile)
                .browserLibraryBadge(.download(download), size: BrowserLibraryBadge.tileSize, staysInside: true)
                .browserDownloadPickUpPicture()
        } badge: {
            EmptyView()
        }
    }

    private var primaryDestination: BrowserUtilityDownloadDestination? {
        BrowserUtilityDownloadDestination.primary(for: download.phase, among: actions.downloadDestinations)
    }

    private var subtitle: Text {
        guard download.phase.isComplete else {
            return BrowserDownloadRowPresentation.resolve(item: download).statusText.view
        }
        let size = download.telemetry.bytesReceived.formatted(.byteCount(style: .file))
        let time = download.createdAt.formatted(date: .omitted, time: .shortened)
        return Text("\(size) · \(time)")
    }
}
