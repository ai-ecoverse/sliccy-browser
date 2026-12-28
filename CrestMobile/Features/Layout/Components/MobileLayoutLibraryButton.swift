import SwiftUI

/// The Library, with the badge its new downloads wear. Held, it lists the
/// Library's views.
struct MobileLayoutLibraryButton: View {
    // MARK: - Variables

    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    var body: some View {
        if form == .menu {
            MobileLayoutButton(command: .toggleLibrary, form: form, context: context)
        } else {
            let profileID = context.browser.shownSpace?.profileID
            let downloads = profileID.map { context.pages.downloadCenter.items(for: $0) } ?? []
            MobileSpaceLibraryButton(
                isOpen: context.libraryIsOpen, downloads: downloads,
                newDownloads: profileID.map { context.pages.downloadCenter.unacknowledgedItems(for: $0) } ?? [],
                badgeColor: downloads.badgeTint(otherwise: context.accent), toggle: context.toggleLibrary,
                open: context.openLibraryList,
                recordFrame: context.model.navigation.utilityPresentation.recordTriggerFrame,
                ending: MobileLayoutMenuEnding(context: context)
            )
            .modifier(MobileLayoutButtonLook(form: form))
            .disabled(context.spaceIsLocked)
        }
    }
}
