import SwiftUI

/// The button of a finished download's row, whose menu lists where the core
/// says the file can go on this device.
struct BrowserDownloadFinishedAction: View {
    // MARK: - Variables

    let action: DownloadRowAction
    let downloadID: UUID

    @Environment(\.libraryRowActions) private var library

    // MARK: - Actions - Presentation

    var body: some View {
        ZStack {
            Image(systemName: action.symbol)
                .accessibilityHidden(true)

            Menu {
                if let library { destinations(in: library) }
            } label: {
                Color.clear
                    .frame(
                        width: BrowserUtilitySwitcherLayout.buttonSize,
                        height: BrowserUtilitySwitcherLayout.buttonSize
                    )
                    .contentShape(.rect)
            }
            .labelStyle(.titleAndIcon)
            .menuIndicator(.hidden)
            .modifier(BrowserPlatformUtilityFilterMenuStyle())
            .frame(
                width: BrowserUtilitySwitcherLayout.buttonSize,
                height: BrowserUtilitySwitcherLayout.buttonSize
            )
            .clipped()
            .accessibilityLabel(Text(action.title))
        }
        .frame(
            width: BrowserUtilitySwitcherLayout.buttonSize,
            height: BrowserUtilitySwitcherLayout.buttonSize
        )
        .help(Text(action.title))
    }

    private func destinations(in library: BrowserLibraryRowActions) -> some View {
        CoreMenuContent(browser: library.browser, assignment: library.assignment) { _ in
            DownloadFileMenu(
                workspaceID: library.browser.family.workspaceID, windowID: library.browser.windowID,
                spaceID: library.assignment.spaceID, downloadID: downloadID)
        }
    }
}
