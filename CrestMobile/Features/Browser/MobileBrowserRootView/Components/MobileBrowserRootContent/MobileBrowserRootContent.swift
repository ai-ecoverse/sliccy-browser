import SwiftUI
import UIKit

struct MobileBrowserRootContent: View, BrowserChromeAnimating {
    @Environment(BrowserSidebarInteractionState.self) var sidebarInteraction

    let model: MobileBrowserRootModel
    let dataDeleter: any BrowserSpaceDataDeleting
    let transientBrowsing: BrowserTransientBrowsingCoordinator
    let suspendsCompactPagePresentation: Bool
    /// Whether the browser holds back its launch, opening nothing yet.
    let holdsStartup: Bool
    /// Whether the page the browser opens on rises over setup as setup hands
    /// over to it.
    let presentsPageOverSetup: Bool
    let togglePrivateBrowsing: () -> Void
    let closePrivateBrowsing: () -> Void

    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.layoutDirection) var layoutDirection
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.browserShortcuts) private var shortcuts
    @Environment(\.commandKeysActHere) private var showsCommandKeys
    @Environment(\.mobileOpenInPrivateBrowsing) var openInPrivateBrowsing
    @Environment(\.openWindow) var openWindow
    @Environment(\.mobileBrowserControlPlacement) var controlPlacement
    @Environment(\.mobileBrowserIsOnClosedDisplay) var isOnClosedDisplay
    /// This browser's window, which holds keys typed for its new tabs.
    @Environment(\.mobileWindowAnchor) var windowAnchor
    /// Whether the window's palettes leave the keyboard down while Crest
    /// opens; absent in setup's copy of the browser.
    @Environment(MobileOpeningKeyboard.self) var openingKeyboard: MobileOpeningKeyboard?
    @State private var spacePagerPresentation = SpacePagerPresentation()
    /// The tab preview of the sidebar that floats over a phone's page.
    @State var floatingSidebarPreview = BrowserTabPreviewState()
    @State var isAddressEditing = false
    /// Whether Site Controls show from the sidebar, which keeps it up.
    @State private var siteControlsHoldSidebar = false
    @State var addressFocusRequest = 0
    @State var commandPaletteMode: BrowserCommandPaletteMode?
    @State var presentedListSheet: MobileBrowserSidebarSpaceSheet?
    /// Site Controls a command opened, rather than their own button.
    @State var presentedSiteControls: MobileSiteControlsRequest?
    @State var storedRegularSidebarWidth: Double
    @State var availableRootSize = CGSize.zero
    /// The size the window's layout goes by.
    @State var settledRootSize = MobileSettledWindowSize()
    @State var keyboard = MobileSoftwareKeyboard.hidden
    @Namespace var compactChromeNamespace
    @Namespace var tabPromotionNamespace
    /// Whether a narrow window may float its sidebar over the page, as the
    /// person chose it. While pages fill the closed iPhone Duo it works as a
    /// phone that floats none, whatever they chose.
    var allowsFloatingSidebar: Bool {
        let appearance = BrowserDeviceAppearanceStore.shared
        return appearance.allowsFloatingSidebar && !(isOnClosedDisplay && appearance.fillsClosedDisplay)
    }
    /// Whether a Quick Window over the tab viewer has its own controls where
    /// the tab viewer's stand. In the side column they stand clear of it.
    var quickWindowTakesBottomControls: Bool {
        transientBrowsing.quickWindowRequest != nil && !controlPlacement.movesControlsToToolbar
    }
    /// Whether what the person is doing in a floating sidebar keeps it up. A
    /// card it shows does while it is read, and so do Site Controls opened
    /// from it and picking its rows, which would end as it left.
    var keepsSidebarVisible: Bool {
        isAddressEditing || sidebarInteraction.sidebarReorderState.isDragging || browser.tabMultiSelection.isPicking
            || sidebarInteraction.tabPreview.shown != nil || floatingSidebarPreview.shown != nil
            || siteControlsHoldSidebar
    }

    init(
        model: MobileBrowserRootModel,
        dataDeleter: any BrowserSpaceDataDeleting,
        transientBrowsing: BrowserTransientBrowsingCoordinator,
        suspendsCompactPagePresentation: Bool,
        holdsStartup: Bool = false,
        presentsPageOverSetup: Bool = false,
        togglePrivateBrowsing: @escaping () -> Void,
        closePrivateBrowsing: @escaping () -> Void
    ) {
        self.model = model
        self.dataDeleter = dataDeleter
        self.transientBrowsing = transientBrowsing
        self.suspendsCompactPagePresentation = suspendsCompactPagePresentation
        self.holdsStartup = holdsStartup
        self.presentsPageOverSetup = presentsPageOverSetup
        self.togglePrivateBrowsing = togglePrivateBrowsing
        self.closePrivateBrowsing = closePrivateBrowsing
        _storedRegularSidebarWidth = State(
            initialValue: Double(model.sidebarWidth)
        )
    }

    /// The keys the palette's rows show, or nil where they show none.
    var shownShortcuts: BrowserShortcutStore? { showsCommandKeys ? shortcuts : nil }

    var body: some View {
        window
            .background { sizeProbe }
            .ignoresSafeArea(
                .keyboard,
                edges: ignoresKeyboardSafeArea ? .bottom : []
            )
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardWillChangeFrameNotification
                )
            ) { notification in
                keyboard = keyboard.followed(by: MobileSoftwareKeyboard(notification: notification))
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardWillHideNotification
                )
            ) { _ in
                keyboard = keyboard.gone()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardDidHideNotification
                )
            ) { _ in
                guard keyboard.changedDisplays else { return }
                keyboard = .hidden
                windowAnchor?.clearKeyboardRoom()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIResponder.keyboardDidChangeFrameNotification
                )
            ) { notification in
                MobileSoftwareKeyboard.clearTrace(reportedBy: notification)
            }
            .onChange(of: navigation.outsideLinkCount) {
                model.settings.dismissSheet()
                presentedListSheet = nil
                dismissCommandPalette()
            }
    }

    /// The window's content with what it presents, apart from the room the
    /// window and the keyboard leave it.
    @ViewBuilder private var window: some View {
        // One reading of the window's commands serves the scene's menu, both
        // Start Page paths and the palette.
        let commands = model.commandReadings.commands(of: self)
        MobileBrowserRootSurface(
            presentation: presentation,
            browser: browser,
            pages: pages,
            navigation: navigation,
            transientBrowsing: transientBrowsing,
            spaceAccess: spaceAccess,
            preferredSidebarWidth: model.sidebarWidth,
            windowLayout: model.windowLayout,
            windowGeometry: model.windowGeometry,
            isCommandPalettePresented: commandPaletteMode != nil,
            showsNotices: !model.showsSettings,
            reduceMotion: reduceMotion,
            didPromoteTransientPage: model.activateSelectedTab,
            compact: compactSurface(commands),
            regular: { regularSurface($0, commands) },
            palette: { contentInsets in
                MobileBrowserCommandPaletteLayer(
                    mode: commandPaletteMode,
                    browser: browser,
                    space: browser.shownSpace,
                    selectedTabID: browser.shownTab?.id,
                    didCommit: model.paletteDidCommit,
                    commands: commands.paletteRegistry(shortcuts: shownShortcuts),
                    isSourceAvailable: model.isPaletteSourceAvailable,
                    dismiss: dismissCommandPalette,
                    morphNamespace: compactChromeNamespace,
                    overlayContentInsets: contentInsets
                )
            }
        )
        .environment(\.spacePagerPresentation, spacePagerPresentation)
        .focusedSceneValue(\.mobileCommands, commands)
        .environment(\.mobileCommands, commands)
        .onAppear { model.performer.work(in: self) }
        .onDisappear { model.leaveCommands() }
        // The sidebar stays in reach beside a Peek or a Quick Window, which
        // Close Tab's keys close first.
        .environment(\.closeTabKeysCloseShownTab, commands.closesShownTab)
        .sheet(isPresented: settingsSheet(overPage: false)) { settingsSheetContent }
        .onChange(of: model.selectionSnapshot, initial: true) { _, _ in
            model.settings.reconcile()
            model.routeSelectedSettingsAction()
        }
        .onChange(of: suspendsCompactPagePresentation) { _, isSuspended in
            if isSuspended { model.settings.dismissSheet() }
        }
        .onChange(of: model.lockedSpaceIDs) {
            model.settings.reconcile()
        }
        .sheet(item: listSheet(overPage: false)) { listSheetContent($0) }
        .sheet(item: siteControlsSheet(overPage: false)) { siteControlsSheetContent($0) }
        // Below the sheets, which get these too: a list's rows have menus, and
        // Settings opens the editor.
        .environment(\.browserCommandRunner, commands)
        .environment(
            \.customizeLayout,
            MobileCustomizeLayoutAction(
                model: model, editsBar: presentation.presentsPageOverTabViewer && showsCompactPageToolbar,
                editsWindow: !presentation.presentsPageOverTabViewer)
        )
        .onChange(of: browser.shownSpace.map(BrowserSpaceRuntimeAssignment.init(space:))) { _, assignment in
            // A list belongs to the Space it opened for, as the sidebar's do.
            if presentedListSheet?.assignment != assignment { presentedListSheet = nil }
        }
        .modifier(
            MobileBrowserRootLifecycleModifier(
                model: model,
                presentation: presentation,
                openNewTab: openLaunchNewTab,
                holdsStartup: holdsStartup,
                isAddressEditing: $isAddressEditing,
                storedSidebarWidth: $storedRegularSidebarWidth
            )
        )
        .onChange(of: showsStartPage, initial: true) { _, showsStartPage in
            openingKeyboard?.windowShows(page: !showsStartPage)
        }
        .onChange(of: allowsFloatingSidebar, initial: true) { _, allows in
            navigation.allowsCompactFloatingSidebar = allows
        }
        .onPreferenceChange(MobileSiteControlsHoldsSidebarKey.self) { siteControlsHoldSidebar = $0 }
        .onChange(of: keepsSidebarVisible, initial: true) { _, keepsSidebarVisible in
            navigation.setTransientSidebarDismissalPaused(keepsSidebarVisible)
        }
    }

    /// Measures the window clear of its safe area but not of the keyboard,
    /// which takes room for a while and never makes a window a smaller one.
    private var sizeProbe: some View {
        Color.clear
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { size in
                availableRootSize = size
                settle()
            }
            .onChange(of: model.windowGeometry.isResizing) { settle() }
            .onChange(of: scenePhase) { settle() }
            .modifier(MobileWindowGeometryReader(geometry: model.windowGeometry))
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .accessibilityHidden(true)
    }

    /// Lays the window out for the size it has, once it may.
    private func settle() {
        var settled = settledRootSize
        guard
            settled.settle(
                at: availableRootSize, isResizing: model.windowGeometry.isResizing, scenePhase: scenePhase)
        else { return }
        settledRootSize = settled
        model.presentationChanged(to: settled.presentation(isPhone: Self.isPhone))
    }
}
