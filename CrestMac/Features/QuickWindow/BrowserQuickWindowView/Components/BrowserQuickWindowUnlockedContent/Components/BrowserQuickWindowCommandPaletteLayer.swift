import AppKit
import SwiftUI

/// A Quick Window's command palette, grown out of its address field: the
/// address stays the input line, the results drop below it, and an address
/// or search the person picks opens in the Quick Window's own page.
struct BrowserQuickWindowCommandPaletteLayer: View {
    // MARK: - Types

    /// Where the Quick Window's address field lies, which the palette grows
    /// out of.
    struct FieldAnchor: PreferenceKey {
        static let defaultValue: Anchor<CGRect>? = nil

        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = value ?? nextValue()
        }
    }

    // MARK: - Variables

    let model: BrowserQuickWindowModel
    let chrome: BrowserChromeState
    let fieldFrame: CGRect?
    /// The namespace in which the palette grows out of the address field.
    let morphNamespace: Namespace.ID
    let openBrowserWindow: () -> Void
    let closeWindow: () -> Void

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // On the window's stage, which plays the palette's arrival and
        // departure in Core Animation.
        BrowserCommandPaletteStageLayer(
            mode: model.spaceModel != nil && fieldFrame != nil ? chrome.commandPaletteMode : nil,
            dimsWindow: false,
            dismiss: chrome.dismissCommandPalette,
            palette: palette(for:dismiss:)
        )
    }

    /// The palette `mode` opens over the Quick Window's Space, which
    /// `dismiss` closes.
    private func palette(for mode: BrowserCommandPaletteMode, dismiss: @escaping () -> Void) -> some View {
        BrowserCommandPalette(
            browser: model.browser,
            space: model.spaceModel,
            selectedTabID: nil,
            initialQuery: mode.initialQuery(over: model.address),
            commands: commands,
            surface: .detached,
            pageID: model.page?.corePage.id,
            didAppear: { [chrome] in chrome.openPalette = $0 },
            isSourceAvailable: { _ in false },
            dismiss: dismiss,
            presentation: .dropping,
            morphNamespace: morphNamespace,
            fieldFrame: fieldFrame,
            destination: BrowserQuickWindowPaletteDestination(
                model: model, isActive: scenePhase == .active, showTab: showTab),
            readPasteboard: BrowserPasteboardStringCache.currentString
        )
        .id(BrowserCommandPalettePresentationIdentity(mode: mode, space: model.spaceModel, source: nil))
        .id(model.page?.corePage.id)
    }

    /// What the palette's other rows do from a Quick Window: a Space moves
    /// the Quick Window there, an archived tab reopens in the browser window,
    /// and an answer is copied. Window commands belong to a browser window,
    /// so the palette offers none.
    private var commands: BrowserCommandPaletteCommandRegistry {
        BrowserCommandPaletteCommandRegistry(
            perform: { _ in false },
            switchSpace: moveToSpace,
            reopenArchivedTab: reopenArchivedTab,
            copy: copy
        )
    }

    // MARK: - Actions - Rows

    /// Shows a tab of the Quick Window's Space in the browser window, as Open
    /// In shows a promoted page there.
    private func showTab(_ target: BrowserTabRuntimeAssignment) -> Bool {
        model.browser.selectSpace(target.spaceID)
        guard model.browser.activateSessionTab(target.tabID, in: target.spaceID) else { return false }
        goToBrowserWindow()
        return true
    }

    private func moveToSpace(_ id: UUID) -> Bool {
        guard let space = model.availableSpaceModels.first(where: { $0.id == id }) else { return false }
        model.selectSpace(BrowserSpaceRuntimeAssignment(space: space))
        return true
    }

    private func reopenArchivedTab(_ id: UUID) -> Bool {
        model.browser.restoreArchivedTab(id)
        goToBrowserWindow()
        return true
    }

    /// Takes the person to the browser window, closing a Quick Window that
    /// never opened a page, as nothing is left in it.
    private func goToBrowserWindow() {
        openBrowserWindow()
        if model.page == nil, model.address.isEmpty { closeWindow() }
    }

    private func copy(_ text: String) {
        chrome.copy(text)
    }
}
