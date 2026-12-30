import SwiftUI

/// A Quick Window's page bar: the shared bar after the window's buttons, with
/// the Quick Window's own field, which edits in place where no palette
/// opens, and the Space it can move its page to at the end.
struct BrowserQuickWindowToolbar: View {
    // MARK: - Variables

    let model: BrowserQuickWindowModel
    @Binding var addressText: String
    @Binding var isAddressEditing: Bool
    let addressFocusRequest: Int
    let commandPaletteHandoff: BrowserCommandPaletteHandoff
    let promote: (BrowserSpaceRuntimeAssignment) -> Void

    @Environment(BrowserChromeState.self) private var chrome: BrowserChromeState?
    @Environment(\.browserMacWindows) private var windows

    var body: some View {
        BrowserPageBar(
            metrics: .quickWindow,
            windowControlsClearance: BrowserQuickWindowLayout.windowControlClearance,
            port: port,
            space: model.spaceModel
        ) {
            BrowserQuickWindowAddressControl(
                model: model,
                addressText: $addressText,
                isAddressEditing: $isAddressEditing,
                addressFocusRequest: addressFocusRequest,
                commandPaletteHandoff: commandPaletteHandoff
            )
        } extensions: {
            if let space = model.spaceModel {
                BrowserEngineToolbarAccessory(page: model.page, space: space, browser: model.browser)
            }
        } trailingAccessory: {
            // Names the Space while there is room, and is cut short before
            // the address field gives up its minimum.
            BrowserPeekDestinationControl(
                browser: model.browser,
                selectedSpaceID: model.selectedAssignment.spaceID,
                style: .toolbar,
                openInSpace: promote
            )
        }
    }

    private var port: BrowserSidebarNavigationPort {
        BrowserSidebarNavigationPort(
            page: { [model] in model.page },
            commands: { [model, chrome, windows] in model.commands(chrome: chrome, windows: windows) },
            browser: model.browser, windowID: nil,
            recordActivity: { [model] in model.recordUserActivity() },
            showHistory: showHistory
        )
    }

    // MARK: - Actions - History

    /// A Quick Window keeps no History of its own: the browser window's opens.
    private func showHistory() {
        windows?.contextBringingBrowserWindowForward()?.chrome.presentUtility(.history)
    }
}
