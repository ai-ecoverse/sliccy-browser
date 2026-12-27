import SwiftUI

/// Site Controls as iPhone and iPad show them: a sheet that rises from the
/// bottom edge, half the screen tall and pulled up for the rest, or on an
/// iPad wide enough a popover under the control that opened them. They stay
/// on the page they opened for and close when the window shows another.
///
/// The closed iPhone Duo keeps a strip down its side clear for the camera and
/// the clock, for the whole height of a sheet. Site Controls take the strip's
/// room while they stand below both, and give it back once pulled up to them.
struct MobileSiteControlsContent: View {
    // MARK: - Static Variables

    /// How far down the closed iPhone Duo its camera and clock reach.
    private static let cameraStripDepth: CGFloat = 160

    // MARK: - Types

    /// What Site Controls show of the window's commands and downloads, which
    /// they follow while open.
    private struct WindowState: Equatable {
        let commandFlags: [Bool]
        let newDownloadCount: Int

        init(commands: MobileBrowserCommandContext?, downloadsAccess: MobileDownloadsMenuAccess?) {
            commandFlags =
                commands.map {
                    [
                        $0.hasActivePage, $0.hasSelectedTab, $0.isLoading, $0.showsSite, $0.isPrivateBrowsing,
                        $0.canSaveSelectedTab, $0.canDuplicateSelectedTab, $0.canArchiveSelectedTab,
                        $0.canToggleReaderMode, $0.canToggleTranslationToolbar, $0.isTranslationToolbarVisible,
                        $0.hasBlockedElements,
                    ]
                } ?? []
            newDownloadCount = downloadsAccess?.newItemCount ?? 0
        }
    }

    // MARK: - Variables

    let usesSheet: Bool
    /// The window's commands and downloads as the window gives them now.
    private let commands: MobileBrowserCommandContext?
    private let downloadsAccess: MobileDownloadsMenuAccess?
    /// The page the window shows now, which Site Controls follow only while
    /// it is the one they opened for.
    private let shownPage: ObjectIdentifier

    @State private var model: SiteControlsModel
    /// The model's platform, kept with it, so what waits for Site Controls to
    /// go away waits on the one the model runs.
    @State private var platform: MobileSiteControls
    /// Whether the sheet's top edge stands below the camera and the clock.
    @State private var isBelowCamera = true
    @Environment(\.mobileBrowserIsOnClosedDisplay) private var isOnClosedDisplay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether Site Controls run on over the strip beside the page.
    private var fillsCameraStrip: Bool { usesSheet && isOnClosedDisplay && isBelowCamera }

    // MARK: - Actions - Drawing

    var body: some View {
        SiteControlsView(model: model)
            .environment(\.siteControlsMetrics, usesSheet ? .sheet : .popover)
            .padding(.top, usesSheet ? CrestSpacing.small : 0)
            .ignoresSafeArea(.container, edges: fillsCameraStrip ? .horizontal : [])
            // A popover stands clear of the keyboard by itself. Once one has
            // been up, iOS goes on keeping its room in every new popover.
            .ignoresSafeArea(usesSheet ? [] : .keyboard)
            .animation(CrestMotion.navigation.unlessReducingMotion(reduceMotion), value: fillsCameraStrip)
            // Read from where the sheet is rather than from the height it
            // settles at, so a drag up gives the strip back on the way.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .global).minY >= Self.cameraStripDepth
            } action: { isBelowCamera in
                self.isBelowCamera = isBelowCamera
            }
            .presentationDetents(usesSheet ? [.medium, .large] : [.large])
            .presentationDragIndicator(usesSheet ? .visible : .hidden)
            // A swipe over the controls scrolls them rather than resizing
            // the sheet, which its grabber still does.
            .presentationContentInteraction(.scrolls)
            .presentationCompactAdaptation(.sheet)
            .accessibilityIdentifier("browser-site-controls-popover")
            // What waits for Site Controls to go away, such as the share
            // sheet, runs once they are gone.
            .onDisappear { platform.didDismiss() }
            // The window gives its commands and downloads anew as it changes;
            // Site Controls follow them while open, for the page they opened
            // for, and close once the window shows another page.
            .onChange(of: WindowState(commands: commands, downloadsAccess: downloadsAccess)) {
                guard shownPage == ObjectIdentifier(platform.mobilePage) else { return }
                platform.follow(commands: commands, downloadsAccess: downloadsAccess)
            }
            .onChange(of: shownPage) {
                guard shownPage != ObjectIdentifier(platform.mobilePage) else { return }
                platform.dismiss()
            }
            .onChange(of: model.page.sitePermissionRequests.current?.id) {
                model.remembersPermission = true
                if model.page.sitePermissionRequests.current != nil { model.showRoot() }
            }
    }

    init(
        browser: BrowserStore, pages: MobileSelectedPageActionPort, page: MobileBrowserPage,
        commands: MobileBrowserCommandContext?, source: CGRect?, hideToolbar: (() -> Void)?,
        downloadsAccess: MobileDownloadsMenuAccess?, usesSheet: Bool, dismiss: @escaping () -> Void
    ) {
        let platform = MobileSiteControls(
            browser: browser, pages: pages, page: page, commands: commands, source: source, hideToolbar: hideToolbar,
            downloadsAccess: downloadsAccess, dismiss: { dismiss() })
        let model = SiteControlsModel(platform: platform)
        platform.openSiteControlsPage = { [weak model] in model?.open($0) }
        self.usesSheet = usesSheet
        self.commands = commands
        self.downloadsAccess = downloadsAccess
        shownPage = ObjectIdentifier(page)
        _platform = State(initialValue: platform)
        _model = State(initialValue: model)
    }
}
