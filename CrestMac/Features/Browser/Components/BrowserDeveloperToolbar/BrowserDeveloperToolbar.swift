import SwiftUI

struct BrowserDeveloperToolbar: View {
    // MARK: - Variables

    let page: BrowserPage
    let browser: BrowserStore
    let pages: BrowserPagePool
    let permissionCenter: BrowserSitePermissionCenter
    /// The browser window that shows the page, or nil in a Quick Window, which
    /// the core knows by its page alone.
    let windowID: UUID?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var address = ""
    @State private var showsSiteSettings = false
    @State private var showsCaptureOptions = false
    @State private var isSiteSettingsPermissionsExpanded =
        BrowserSitePermissionDisclosure.defaultIsExpanded

    var body: some View {
        toolbar
            .onAppear(perform: synchronizeAddress)
            .onChange(of: page.live.displayURL) { _, _ in synchronizeAddress() }
    }

    // MARK: - Actions - Drawing

    private var toolbar: some View {
        BrowserPageToolbarSurface(label: "Developer Toolbar", identifier: "developer-toolbar") {
            controls
        } background: {
            BrowserDeveloperToolbarBackground(isOpaque: reduceTransparency)
        }
    }

    private var controls: some View {
        HStack(spacing: BrowserDeveloperToolbarMetrics.itemSpacing) {
            BrowserDeveloperViewportMenu(page: page, core: browser.core, choose: choose)
            BrowserDeveloperToolbarDivider()
            BrowserDeveloperSiteSettingsControl(
                page: page,
                permissionCenter: permissionCenter,
                isPresented: $showsSiteSettings,
                permissionsExpansion: $isSiteSettingsPermissionsExpanded
            )
            BrowserDeveloperAddressField(address: $address, navigate: navigate)
            ViewThatFits(in: .horizontal) {
                actionControls.fixedSize(horizontal: true, vertical: false)
                overflowMenu
            }
        }
    }

    private var actionControls: some View {
        HStack(spacing: BrowserDeveloperToolbarMetrics.itemSpacing) {
            BrowserDeveloperToolbarButton(
                label: "Copy Page Link",
                systemImage: "link",
                command: .copyPageLink,
                action: page.copyDeveloperPageLink
            )
            BrowserDeveloperToolbarDivider()
            BrowserDeveloperCaptureControls(
                page: page,
                showsCaptureOptions: $showsCaptureOptions
            )
            BrowserDeveloperToolbarDivider()
            BrowserDeveloperInspectorControls(page: page)
        }
    }

    private var overflowMenu: some View {
        Menu {
            CoreMenuAnswerRows(
                core: browser.core, question: DeveloperToolsMenu(context: context, offersImageClipboard: true),
                choose: choose)
        } label: {
            Image(systemName: "ellipsis")
                .frame(
                    width: BrowserDeveloperToolbarMetrics.buttonSize, height: BrowserDeveloperToolbarMetrics.buttonSize)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Developer Tools")
        .accessibilityIdentifier("developer-tools-overflow")
        .help("Developer Tools")
    }

    // MARK: - Actions - Menus

    /// Where the toolbar's menus act: on the page it stands over, which needn't
    /// be the one the window's commands act on.
    private var context: CommandContext {
        CommandContext(
            windowID: windowID, pageID: page.corePage.id, layoutDirection: .leftToRight,
            pageFacts: CommandPageFacts(
                hasDocument: page.live.documentURL != nil, currentZoom: Double(page.pageZoom),
                canToggleReaderMode: page.readerModeState.canToggle,
                isReaderModeActive: page.readerModeState.isActive, canFindAgain: page.canFindAgain,
                hasDeveloperViewport: page.developerViewport != nil,
                isDeveloperModeEnabled: page.isDeveloperModeEnabled, canCapture: page.canCapture,
                canOpenNextExtension: false, canAddToHomeScreen: false, canHideToolbar: false,
                lacksToolbarRoom: false),
            fromKeys: false)
    }

    private func choose(_ choice: MenuChoice) {
        browser.core.choose(choice, in: context)
    }

    // MARK: - Actions - Address

    private func synchronizeAddress() {
        address = page.live.displayURL?.absoluteString ?? ""
    }

    /// Loads what the person typed, which the core resolves by the Space's
    /// address rules.
    private func navigate() {
        let input = address
        if pages.activePage === page {
            browser.navigateSelectedTab(to: input)
            guard pages.navigate(to: input) else { return }
        } else {
            guard page.corePage.navigate(to: input) else { return }
        }
        synchronizeAddress()
    }
}
