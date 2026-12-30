import SwiftUI

// The places where an engine contributes its own site-scoped content to a
// shared surface: the Site Settings permission list, Site Controls'
// extension tiles and page, the top of a Space's sidebar, and a Quick Window's toolbar. The presentation layer composes
// these names and never mentions an engine's types; each engine's module
// supplies its own implementation of them. The declarations below are the
// WebKit composition — the Chromium framework has its own file, and neither is
// compiled into the other's target: the Chromium framework excludes this file
// in project.yml.

/// Crest's own per-site permission list. WebKit has no permission UI of its
/// own, so the decisions come from Crest's permission centre; each open page's
/// `BrowserPageSitePermissionSession` carries a change to the page at once.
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

/// WebKit's port ships no extensions, so Site Controls has no tiles to add.
struct BrowserEngineSiteControlsTiles: View {
    let page: BrowserPage
    let space: SpaceModel
    let url: URL?
    let dismiss: () -> Void

    /// Whether Site Controls show the engine's extensions for `page`.
    static func offers(_ page: BrowserPage) -> Bool { false }

    var body: some View { EmptyView() }
}

/// Nor an Extensions page.
struct BrowserEngineSiteControlsExtensionsPage: View {
    let page: BrowserPage
    let space: SpaceModel
    let url: URL?
    let dismiss: () -> Void

    var body: some View { EmptyView() }
}

/// No extension popups without extensions.
enum BrowserEngineExtensionPopups {
    @MainActor static func closeAll() {}
}

/// No pinned extensions on a layout's cells without extensions.
struct BrowserEngineLayoutExtensions: View {
    let space: SpaceModel
    let page: BrowserPage?
    let browser: BrowserStore
    let arrangement: BrowserPinnedExtensionArrangement
    var mayAct: () -> Bool = { true }

    var body: some View { EmptyView() }

    /// How many extensions `space` has pinned: none without extensions.
    @MainActor static func pinCount(in space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> Int { 0 }
}

/// No Extensions list without extensions.
struct BrowserEngineExtensionsList: View {
    let space: SpaceModel
    let page: BrowserPage?
    let browser: BrowserStore
    let control: CGRect
    let growsUp: Bool
    let showsRows: Bool
    let close: (@escaping @MainActor () -> Void) -> Void

    var body: some View { EmptyView() }

    /// Whether the window's engine lists extensions: not without them.
    @MainActor static func offers(_ space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> Bool { false }

    /// How tall the list stands: nothing without extensions.
    @MainActor static func height(of space: SpaceModel, page: BrowserPage?, browser: BrowserStore) -> CGFloat { 0 }
}

/// No pinned extension actions in a Quick Window's toolbar without extensions.
struct BrowserEngineToolbarAccessory: View {
    let page: BrowserPage?
    let space: SpaceModel
    let browser: BrowserStore
    var mayAct: () -> Bool = { true }

    var body: some View { EmptyView() }
}
