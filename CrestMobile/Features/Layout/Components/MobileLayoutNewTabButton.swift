import SwiftUI

/// New Tab. Held, it lists the tabs the shown Space closed last.
struct MobileLayoutNewTabButton: View {
    // MARK: - Variables

    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    var body: some View {
        if form == .menu {
            MobileLayoutButton(command: .newTab, form: form, context: context)
        } else {
            MobileSpaceNewTabButton(
                browser: context.browser, spaceAccess: context.spaceAccess, openNewTab: context.openNewTab,
                reopen: context.reopenClosedTab, showArchive: { context.openLibraryList(.archive) },
                ending: MobileLayoutMenuEnding(context: context)
            )
            .modifier(MobileLayoutButtonLook(form: form))
            .disabled(context.spaceIsLocked)
        }
    }
}
