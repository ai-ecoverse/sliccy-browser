import SwiftUI

/// The Library button: opens the shown Space's Library on all it keeps, or
/// closes it, as the Mac's does. Beside the page the Library takes the
/// sidebar's place; where the sidebar is the screen it comes up as a sheet.
///
/// A badge counts downloads nobody has looked at, ringed while any runs, and
/// stays up with a download's arrow while one runs that has been seen. The
/// button bounces as a download lands. Held, it lists
/// the Library's views in its picker's order and opens the one chosen, as a
/// bar's back button lists history: a menu with a primary action, since a
/// bar item would turn a context menu into the menu a tap opens. All leads
/// the list, so a bar that folds the button into its overflow menu, where
/// only the list is left, still opens the Library on everything.
struct MobileSpaceLibraryButton: View {
    // MARK: - Variables

    let isOpen: Bool
    let downloads: [DownloadState]
    let newDownloads: [DownloadState]
    let badgeColor: Color
    let toggle: () -> Void
    /// Opens the Library on one of its views.
    let open: (BrowserUtilitySurface) -> Void
    /// Reports where the button lies, so a finished download flies to it.
    let recordFrame: (CGRect) -> Void
    /// The rows the menu ends with where the button is a piece of the window's
    /// own layout, or nil.
    var ending: MobileLayoutMenuEnding?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Menu {
            Group {
                ForEach(BrowserUtilitySurface.libraryViews) { view in
                    Button(String(localized: view.libraryViewTitle), systemImage: view.systemImage) {
                        open(view)
                    }
                }
                if let ending { ending } else { MobileWindowCustomizeMenuRow() }
            }
            .crestMenuActionLabelStyle()
        } label: {
            // On the label alone, so the menu's own symbols stay outlined.
            MobileSpaceUtilityButtonLabel(title: "Library", systemImage: "books.vertical")
                .symbolVariant(isOpen ? .fill : .none)
        } primaryAction: {
            toggle()
        }
        .menuStyle(.button)
        .foregroundStyle(.primary)
        .symbolEffect(.bounce, value: reduceMotion ? nil : newDownloads.first?.id)
        .modifier(
            MobileSpaceUtilityBadge(
                count: newDownloads.count,
                tint: badgeColor,
                progress: downloads.notificationProgress,
                isTransferring: downloads.contains { $0.phase.isTransferring }
            )
        )
        .accessibilityLabel(Text(BrowserUtilitySurface.library.title))
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("library-button")
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            recordFrame(frame)
        }
    }

    private var accessibilityValue: String {
        let state = isOpen ? String(localized: "Open") : String(localized: "Closed")
        guard !newDownloads.isEmpty else { return state }
        return String(localized: "\(state), \(newDownloads.count) new downloads")
    }
}

#if DEBUG
    #Preview("Download badge") {
        @Previewable @State var isOpen = false
        let fixture = BrowserUtilityListPreviewFixture.self
        // New and running, seen and running, and a failure nobody has seen.
        let states: [(downloads: [DownloadState], new: [DownloadState])] = [
            ([fixture.activeDownload, fixture.finishedDownload], [fixture.finishedDownload]),
            ([fixture.activeDownload], []),
            ([fixture.failedDownload], [fixture.failedDownload]),
        ]
        HStack(spacing: CrestSpacing.large) {
            ForEach(states.indices, id: \.self) { index in
                let state = states[index]
                MobileSpaceLibraryButton(
                    isOpen: isOpen, downloads: state.downloads, newDownloads: state.new,
                    badgeColor: state.downloads.badgeTint(otherwise: SpaceBranding.fallbackColor.color),
                    toggle: { isOpen.toggle() }, open: { _ in }, recordFrame: { _ in }
                )
            }
        }
        .padding()
    }
#endif
