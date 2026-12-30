import SwiftUI

/// The Space header's overflow menu, whose rows the core lays out for the
/// device it is on.
struct BrowserSpaceHeaderActionsMenu: View {
    // MARK: - Variables

    /// What the sidebar does to the Space's tabs, which Tidy runs through.
    let tabActions: BrowserSidebarTabActions
    let metrics: BrowserSpaceHeaderMetrics
    /// Opens saved passwords over the sidebar. Nil where the shell reaches them
    /// elsewhere, and the core offers no row for them.
    var showPasswords: (() -> Void)?
    /// The ink of its glyph: the title's, or that of the controls beside it.
    var ink: HierarchicalShapeStyle = .primary

    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?

    private var browser: BrowserStore { tabActions.browser }

    private var surface: SidebarMenuSurface {
        SidebarMenuSurface(
            selectsItems: true, picksByTapping: capabilities.picksByTapping, opensTabs: capabilities.opensNewTabs,
            customizesLayout: true)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        styledMenu
            .tint(ink)
            .help("Space Actions")
            .accessibilityIdentifier("space-actions")
            .accessibilityLabel("Space actions")
    }

    /// `BorderlessButtonMenuStyle` is macOS's alone, and it is what keeps the
    /// ellipsis reading as a bare glyph rather than as a bordered popup. The
    /// compact shell's menu already draws that way without being asked.
    @ViewBuilder
    private var styledMenu: some View {
        #if os(macOS)
            menu
                .menuIndicator(.hidden)
                .menuStyle(.borderlessButton)
                .fixedSize()
        #elseif os(visionOS)
            // visionOS draws a menu as a bordered button, which a primary
            // tint fills; borderless, it reads as the glyph.
            menu
                .buttonStyle(.borderless)
        #else
            menu
        #endif
    }

    private var menu: some View {
        CoreMenu(browser: browser, assignment: tabActions.assignment, surface: surface, follow: follow) { context in
            SpaceHeaderMenu(
                workspaceID: browser.family.workspaceID, spaceID: tabActions.assignment.spaceID, context: context,
                tidyIsReady: TabTidying.shared.isReady, canTidy: tabActions.canTidy, surface: surface)
        } face: {
            label
        }
        .labelStyle(.titleAndIcon)
    }

    @ViewBuilder
    private var label: some View {
        let glyph = Image(systemName: "ellipsis")
            .font(metrics.actionsGlyph?.font)
            .frame(
                width: metrics.actionsControlSize,
                height: metrics.actionsControlSize
            )

        if metrics.expandsActionsHitArea {
            glyph.contentShape(.rect)
        } else {
            glyph
        }
    }

    // MARK: - Actions - Following

    /// Does what only this sidebar can of what a row asks for.
    private func follow(_ action: PlatformAction) {
        switch action {
        case .beginFolderRename(let made):
            guard let space = browser.spaceModel(made.spaceID) else { return }
            sidebarInteraction?.beginRenaming(folder: made.folderID, in: space)
        case .showPasswords: showPasswords?()
        case .tidyOpenTabs: tabActions.startTidying()
        default: break
        }
    }
}
