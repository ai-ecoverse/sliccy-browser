#if CREST_CHROMIUM_HOST
    import SwiftUI

    // The Chromium composition of the engine-contributed site sections. The names
    // and signatures match the WebKit file in CrestMac; only one of the two is ever
    // compiled into a target, so the shared presentation layer composes these
    // without naming an engine or asking a compile-time condition of its own.

    /// Crest's per-Space record decides site permissions on this engine too. Each
    /// open page's `BrowserPageSitePermissionSession` applies a change to the engine
    /// at once rather than on the next page load.
    struct BrowserEngineSitePermissionsSection: View {
        let page: BrowserPage
        let origin: SiteOrigin
        let permissionCenter: BrowserSitePermissionCenter
        @Binding var isExpanded: Bool

        var body: some View {
            BrowserSitePermissionDisclosure(
                origin: origin,
                spaceID: page.spaceID,
                permissionCenter: permissionCenter,
                isExpanded: $isExpanded
            )
        }
    }

    /// The page's extension tiles in Site Controls, while it runs in Chromium.
    struct BrowserEngineSiteControlsTiles: View {
        let page: BrowserPage
        /// The page's Space in the read model.
        let space: SpaceModel
        let url: URL?
        let dismiss: () -> Void

        /// Whether Site Controls show the engine's extensions for `page`: it
        /// runs in Chromium.
        static func offers(_ page: BrowserPage) -> Bool { page.chromiumPage != nil }

        var body: some View {
            if let native = page.chromiumPage {
                ChromiumExtensionControls(page: native, space: space, url: url, dismiss: dismiss)
            }
        }
    }

    /// Site Controls' Extensions page: the page's extensions, Manage
    /// Extensions, and Install Extension on a Chrome Web Store page.
    struct BrowserEngineSiteControlsExtensionsPage: View {
        let page: BrowserPage
        /// The page's Space in the read model.
        let space: SpaceModel
        let url: URL?
        let dismiss: () -> Void

        var body: some View {
            if let native = page.chromiumPage {
                ChromiumExtensionsPage(page: native, space: space, url: url, dismiss: dismiss)
            }
        }
    }

    /// A Space's pinned extensions on a layout piece's cells, run on the page
    /// of the Space's shown tab.
    struct BrowserEngineLayoutExtensions: View {
        /// The Space whose extensions these are, in the read model.
        let space: SpaceModel
        let page: BrowserPage?
        let browser: BrowserStore
        let arrangement: BrowserPinnedExtensionArrangement
        /// Whether an action may run or open its menu now, asked again at the
        /// press, after the piece last drew.
        var mayAct: () -> Bool = { true }

        var body: some View {
            if browser.core.state.defaultEngineSupports(.extensions) || page?.chromiumPage != nil {
                BrowserPinnedExtensionStrip(
                    page: page?.chromiumPage, space: space, arrangement: arrangement,
                    preparesProfile: browser.selectedSpaceID == space.id || page?.chromiumPage != nil,
                    mayAct: mayAct)
            }
        }

        /// How many extensions `space` has pinned, as many as its piece
        /// shows on `page`: a cell each.
        @MainActor static func pinCount(in space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> Int {
            guard browser.core.state.defaultEngineSupports(.extensions) || page?.chromiumPage != nil else { return 0 }
            return ChromiumComposition.extensions.pinnedActions(for: space.identity, page: page?.chromiumPage).count
        }
    }

    /// The Extensions button's list in a customized layout: every extension
    /// the Space has, Install on a Chrome Web Store page, and Manage
    /// Extensions.
    struct BrowserEngineExtensionsList: View {
        /// The Space whose extensions these are, in the read model.
        let space: SpaceModel
        /// The page of the Space's shown tab, which they run on.
        let page: BrowserPage?
        let browser: BrowserStore
        /// Where the button that opened the list stands in its window, which
        /// a popup opens under.
        let control: CGRect
        /// Whether the list grows up from its button, so its rows come in
        /// from the foot.
        let growsUp: Bool
        /// Whether the rows show, as the plate stands grown.
        let showsRows: Bool
        /// Folds the list, then does what a row leads to.
        let close: (@escaping @MainActor () -> Void) -> Void

        var body: some View {
            if Self.offers(space, page: page, browser: browser) {
                ChromiumExtensionsList(
                    space: space, page: page?.chromiumPage, url: page?.live.documentURL, control: control,
                    growsUp: growsUp, showsRows: showsRows, close: close)
            }
        }

        /// Whether the window's engine lists `space`'s extensions: it runs
        /// them by default, or runs `page`.
        @MainActor static func offers(_ space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> Bool {
            browser.core.state.defaultEngineSupports(.extensions) || page?.chromiumPage != nil
        }

        /// How tall the list stands with every row it holds.
        @MainActor static func height(of space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> CGFloat {
            guard offers(space, page: page, browser: browser) else { return 0 }
            return ChromiumExtensionsList.height(of: space, page: page?.chromiumPage, url: page?.live.documentURL)
        }
    }

    /// The extension popups shown over Crest's windows.
    enum BrowserEngineExtensionPopups {
        /// Closes the extension popup each browser window shows, as a Space
        /// relocks, so none outlives the Space it was opened from.
        @MainActor static func closeAll() {
            guard let host = ChromiumComposition.engineHost else { return }
            for case let window as BrowserMacWindow in NSApp.windows {
                guard let windowID = window.windowID else { continue }
                host.closeExtensionPopup(inWindow: windowID)
            }
        }
    }

    /// The pinned extension actions in a Quick Window's toolbar, run on its page.
    struct BrowserEngineToolbarAccessory: View {
        let page: BrowserPage?
        /// The Space the Quick Window browses, in the read model.
        let space: SpaceModel
        let browser: BrowserStore
        /// Whether an action may run or open its menu now, asked again at the
        /// press, after the toolbar last drew.
        var mayAct: () -> Bool = { true }

        var body: some View {
            if browser.core.state.defaultEngineSupports(.extensions) || page?.chromiumPage != nil {
                BrowserPinnedExtensionStrip(page: page?.chromiumPage, space: space, placement: .toolbar, mayAct: mayAct)
            }
        }
    }

    /// The Extensions settings destination, composed by the engine that has them.
    struct BrowserEngineExtensionSettingsPane: View {
        let browser: BrowserStore
        let spaceAccess: BrowserSpaceAccessController
        /// The one Space whose extensions the pane shows, or nil to pick one.
        var spaceID: UUID?

        var body: some View {
            BrowserExtensionSettingsPane(browser: browser, spaceAccess: spaceAccess, fixedSpaceID: spaceID)
        }
    }
#endif
