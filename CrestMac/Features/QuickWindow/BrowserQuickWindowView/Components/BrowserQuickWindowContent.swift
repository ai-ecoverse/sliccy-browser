import SwiftUI

struct BrowserQuickWindowContent: View {
    let model: BrowserQuickWindowModel
    let spaceAccess: BrowserSpaceAccessController
    let dismiss: () -> Void
    let openBrowserWindow: () -> Void

    var body: some View {
        Group {
            if let space = model.spaceModel,
                spaceAccess.isLocked(space)
            {
                BrowserSpaceAccessView(
                    space: space,
                    accessController: spaceAccess,
                    otherSpaces: BrowserTransientSpaceMenuRows(
                        browser: model.browser, select: { model.selectSpace($0) })
                )
            } else if model.spaceModel != nil {
                BrowserQuickWindowUnlockedContent(
                    model: model,
                    spaceAccess: spaceAccess,
                    dismiss: dismiss,
                    openBrowserWindow: openBrowserWindow
                )
            } else {
                ContentUnavailableView {
                    Label {
                        Text("Space Unavailable").font(CrestTypography.displayPage)
                    } icon: {
                        Image(systemName: "square.grid.2x2")
                    }
                } description: {
                    Text("This Quick Window cannot reconnect to its original browsing profile.")
                }
            }
        }
    }
}
