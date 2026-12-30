import AppKit
import SwiftUI

// MARK: - Types

/// The stores a focused browser window presents, which the menu bar's and the
/// engine's commands act on.
struct BrowserMacWindowContext {
    let browser: BrowserStore
    let pages: BrowserPagePool
    let chrome: BrowserChromeState
    let windowID: UUID
}

extension EnvironmentValues {
    /// The shell's windows, which every window's content can open others
    /// through; nil outside a shell window.
    @Entry var browserMacWindows: BrowserMacWindows? = nil
}

/// Every window the shell opens, by kind and identity: it opens each one, or
/// brings forward the one already open under its identity, knows which one
/// the person is using, and lets go of what goes with each as it closes.
@MainActor
final class BrowserMacWindows {
    // MARK: - Static Variables

    private static let launchFramesKey = "crest.window.launchFrames"

    // MARK: - Types

    private struct LaunchFrame: Codable {
        let frame: CGRect
        let screen: CGRect
    }

    /// A Quick Window's content, which answers for the window it shows in.
    private struct QuickWindow {
        let model: BrowserQuickWindowModel
        let request: QuickRequest
        /// The window's own notices, such as a copied link's.
        let chrome: BrowserChromeState
        /// Does what the core asks of the window.
        let performer: BrowserMacActionPerformer
        /// The app the window opened over, whose link it shows, which has
        /// the focus again once the person closes it.
        var source: BrowserQuickWindowSourceApp?
    }

    /// The request a Quick Window shows now, which its content can revise.
    private final class QuickRequest {
        var value: BrowserQuickWindowRequest

        init(_ value: BrowserQuickWindowRequest) {
            self.value = value
        }
    }

    /// Keeps a Quick Window's title on what its page shows.
    private struct QuickWindowTitle: ViewModifier {
        let model: BrowserQuickWindowModel
        let request: QuickRequest
        weak var window: NSWindow?

        func body(content: Content) -> some View {
            content.onChange(of: model.windowTitle(for: request.value), initial: true) { _, title in
                window?.title = title
            }
        }
    }

    // MARK: - Variables

    private unowned let application: BrowserMacApplication
    /// The engine that owns the process, which the commands only it can run
    /// ask.
    unowned let engineHost: any BrowserMacEngineHost

    /// The engine and version the build runs pages in, where it names one,
    /// as About Crest credits it.
    var engineCredits: String? { engineHost.aboutCredits }

    /// The windows open now, in the order they opened.
    private var controllers: [BrowserMacWindowController] = []
    /// The content of each Quick Window open now, by its identity.
    private var quickWindows: [UUID: QuickWindow] = [:]
    /// The windows open for windows extensions asked for, each of which
    /// closes with the extension's window, and closes it.
    private var extensionWindowIDs: Set<UUID> = []
    /// Does what the core asks of the private window, once it opened.
    private var privatePerformer: BrowserMacActionPerformer?
    /// Does what the core asks of the application where no browser window or
    /// Quick Window has the keyboard.
    private lazy var applicationPerformer = BrowserMacApplicationActionPerformer(
        browser: application.browser, pages: application.pages, chrome: application.chrome, windows: self,
        spaceAccess: application.spaceAccess)
    /// The windows this launch opens, held back while first-run setup stands
    /// in front of them.
    private var heldLaunch: LaunchWindowPlan?
    /// Where the windows of the last quit were, until this launch opens them.
    private var launchFrames: [UUID: LaunchFrame] = [:]

    /// The window of the person's Spaces they are using: the key one, or the
    /// main one, or any.
    var activeBrowserWindow: NSWindow? {
        let browsing = controllers.filter(\.kind.hasWindowModel).map(\.window)
        if let key = NSApp.keyWindow, browsing.contains(where: { $0 === key }) { return key }
        return browsing.first { $0.isMainWindow } ?? browsing.first
    }

    /// The model of the key window, when it is a browser window over the
    /// person's own Spaces.
    var activeWindowModel: BrowserMacWindowModel? {
        windowModel(showing: NSApp.keyWindow)
    }

    /// The stores of the key window, when it is a browser or the private window.
    var activeContext: BrowserMacWindowContext? {
        context(showing: NSApp.keyWindow)
    }

    /// The commands as they run where the person is: in the key browser window
    /// or Quick Window, or, while another window or none is key, where only
    /// the commands that need no window run. Over an extension's popup they run
    /// in the window it hangs from, as the popup's own keys reach Crest from
    /// inside it.
    var keyActions: BrowserCommandActions {
        let key = NSApp.keyWindow
        if let actions = actions(showing: key) { return actions }
        if var actions = actions(showing: key?.parent) {
            actions.windowsInFront.append(.extensionPopup)
            return actions
        }
        return applicationActions(inFront: controller(showing: key) == nil ? [] : [.appWindow])
    }

    /// Whether the key window is a Quick Window.
    var isQuickWindowKey: Bool {
        controller(showing: NSApp.keyWindow)?.kind == .quick
    }

    /// Respect the visible window order on a Dock click. When none is visible,
    /// keep the usual choice of window to unhide or restore from the Dock.
    var windowToBringForward: BrowserMacWindowController? {
        for window in NSApp.orderedWindows where window.isVisible && !window.isMiniaturized {
            if let controller = controller(showing: window) { return controller }
        }
        if let window = activeBrowserWindow, let controller = controller(showing: window) { return controller }
        return [BrowserMacWindowKind.private, .quick, .setup].lazy.compactMap { kind in
            self.controllers.first { $0.kind == kind }
        }.first
    }

    // MARK: - Initializers

    init(application: BrowserMacApplication, engineHost: any BrowserMacEngineHost) {
        self.application = application
        self.engineHost = engineHost
        // A window hears what the core asks of it. The rest is asked of a Quick
        // Window, which the core knows by its page, or of the application.
        application.browser.core.follow(PlatformActionRequested.self, owner: self) { [weak self] requested in
            guard let self, requested.windowID == nil else { return }
            requested.action.perform(on: performer(showing: requested.pageID))
        }
    }

    // MARK: - Actions - Updates

    /// Checks for updates, as the application's menu asks.
    func checkForUpdates() {
        application.softwareUpdates.checkForUpdates()
    }

    // MARK: - Actions - Lookup

    /// The window open under the core's identity `id`, or with none, the
    /// window an engine surface with no window of its own is shown in.
    func window(for id: UUID?) -> NSWindow? {
        guard let id else { return controllers.first(where: \.kind.hasWindowModel)?.window }
        return controllers.first { $0.windowID == id && $0.kind.identifier == nil }?.window
    }

    /// The identity of the browser window `window` is, over the person's own
    /// Spaces, or nil.
    func browserWindowID(of window: NSWindow) -> UUID? {
        controller(showing: window).flatMap { $0.kind.hasWindowModel ? $0.windowID : nil }
    }

    /// The identity of the window `window` is, when it shows a page row that
    /// can hold a side panel, or nil for setup, a Quick Window or any window
    /// the shell did not open.
    func pageRowWindowID(of window: NSWindow) -> UUID? {
        controller(showing: window).flatMap { $0.kind.hasPageRow ? $0.windowID : nil }
    }

    /// Whether a browser window is open under `id`.
    func isBrowserWindowOpen(_ id: UUID) -> Bool {
        controllers.contains { $0.kind.hasWindowModel && $0.windowID == id }
    }

    /// Whether `id` is the private window's identity while it is open.
    func isPrivateWindow(_ id: UUID) -> Bool {
        controllers.contains { $0.kind == .private && $0.windowID == id }
    }

    /// The stores of the window a menu command that needs a browser window
    /// runs in: the key browser or private window; else the browser window the
    /// person used, brought forward; else a new browser window. A Quick Window
    /// or setup being key never opens another window for the command.
    func contextBringingBrowserWindowForward() -> BrowserMacWindowContext? {
        if let context = activeContext { return context }
        let coordinator = application.windowCoordinator
        if let window = activeBrowserWindow, let controller = controller(showing: window),
            let model = coordinator.existingModel(for: controller.windowID)
        {
            controller.bringForward()
            return Self.context(of: model)
        }
        let request = BrowserMacWindowRequest.normal(sourceWindowID: nil)
        open(request, activation: .key)
        return coordinator.existingModel(for: request.id).map(Self.context(of:))
    }

    /// What does the core's requests in that window, brought forward or opened
    /// the same way.
    func performerBringingBrowserWindowForward() -> BrowserMacActionPerformer? {
        guard let context = contextBringingBrowserWindowForward() else { return nil }
        if context.windowID == application.privatePages.windowID { return privatePerformer }
        return application.windowCoordinator.existingModel(for: context.windowID)?.performer
    }

    /// What does a request no browser window hears: about the page `pageID`,
    /// the Quick Window that shows it, or the application for a tab's page an
    /// agent works in with no window open; and otherwise the key Quick Window,
    /// or the application.
    private func performer(showing pageID: UUID?) -> BrowserMacActionPerformer {
        let key = NSApp.keyWindow
        let asked =
            if let pageID {
                quickWindows.values.first { $0.model.page?.corePage.id == pageID }
            } else {
                quickWindow(showing: key) ?? quickWindow(showing: key?.parent)
            }
        return asked?.performer ?? applicationPerformer
    }

    private static func context(of model: BrowserMacWindowModel) -> BrowserMacWindowContext {
        BrowserMacWindowContext(
            browser: model.browser, pages: model.pages, chrome: model.chrome, windowID: model.id)
    }

    private func controller(showing window: NSWindow?) -> BrowserMacWindowController? {
        guard let window else { return nil }
        return controllers.first { $0.window === window }
    }

    /// The model of `window`, when it is a browser window over the person's
    /// own Spaces.
    private func windowModel(showing window: NSWindow?) -> BrowserMacWindowModel? {
        guard let controller = controller(showing: window), controller.kind.hasWindowModel else { return nil }
        return application.windowCoordinator.existingModel(for: controller.windowID)
    }

    /// The stores of `window`, when it is a browser or the private window.
    private func context(showing window: NSWindow?) -> BrowserMacWindowContext? {
        if controller(showing: window)?.kind == .private {
            return BrowserMacWindowContext(
                browser: application.privateBrowser, pages: application.privatePages,
                chrome: application.privateChrome, windowID: application.privatePages.windowID)
        }
        return windowModel(showing: window).map(Self.context(of:))
    }

    /// The commands as they run in the browser window `windowID`, or, when it
    /// is nil or closed, with no window in front.
    func actions(in windowID: UUID?) -> BrowserCommandActions {
        guard let model = windowID.flatMap({ application.windowCoordinator.existingModel(for: $0) }) else {
            return applicationActions(inFront: [])
        }
        return actions(in: Self.context(of: model))
    }

    /// The commands as they run in `window`, a browser window or a Quick
    /// Window, whether or not it shows a page yet.
    private func actions(showing window: NSWindow?) -> BrowserCommandActions? {
        if let context = context(showing: window) { return actions(in: context) }
        guard let quickWindow = quickWindow(showing: window) else { return nil }
        return BrowserCommandActions(
            browser: quickWindow.model.browser, pages: quickWindow.performer.pages, chrome: quickWindow.chrome,
            windows: self, spaceAccess: application.spaceAccess, isInBrowserWindow: false,
            targetWindowID: quickWindow.request.value.targetWindowID, quickWindowPage: quickWindow.model.page,
            windowsInFront: [.quickWindow])
    }

    private func actions(in context: BrowserMacWindowContext) -> BrowserCommandActions {
        BrowserCommandActions(
            browser: context.browser, pages: context.pages, chrome: context.chrome, windows: self,
            spaceAccess: application.spaceAccess, targetWindowID: context.windowID)
    }

    /// The commands as they run while no browser window or Quick Window has the
    /// keyboard, behind what `fronts` says has it.
    private func applicationActions(inFront fronts: [CommandFront]) -> BrowserCommandActions {
        BrowserCommandActions(
            browser: application.browser, pages: application.pages, chrome: application.chrome, windows: self,
            spaceAccess: application.spaceAccess, isInBrowserWindow: false, windowsInFront: fronts)
    }

    private func quickWindow(showing window: NSWindow?) -> QuickWindow? {
        guard let controller = controller(showing: window), controller.kind == .quick else { return nil }
        return quickWindows[controller.windowID]
    }

    private func controller(_ kind: BrowserMacWindowKind, id: UUID? = nil) -> BrowserMacWindowController? {
        controllers.first { $0.kind == kind && (id == nil || $0.windowID == id) }
    }

    /// Whether a window of `kind` is open now.
    func isOpen(_ kind: BrowserMacWindowKind) -> Bool {
        controller(kind) != nil
    }

    /// Brings forward the window of `kind` already open, when one window of
    /// the kind is open at a time. Answers whether there was one.
    private func bringForwardOpenWindow(of kind: BrowserMacWindowKind) -> Bool {
        guard kind.isSingleton, let existing = controller(kind) else { return false }
        existing.present(.key)
        return true
    }

    // MARK: - Actions - Launch

    /// AppKit can report a successful frame restore on the wrong display.
    /// Keep the actual frames alongside the window identities saved at quit.
    func rememberFramesForLaunch() {
        var frames: [UUID: LaunchFrame] = [:]
        for controller in controllers where controller.kind.savesFrame {
            let window = controller.window
            guard !window.styleMask.contains(.fullScreen), let screen = window.screen else { continue }
            frames[controller.windowID] = LaunchFrame(frame: window.frame, screen: screen.frame)
        }
        BrowserLaunchEnvironment.current.deviceDefaults.set(
            try? JSONEncoder().encode(frames), forKey: Self.launchFramesKey)
    }

    /// Use the snapshot only on the next launch, whatever that launch opens.
    /// If a display moved or went away, let AppKit adapt the autosaved frame
    /// to the new arrangement.
    private func takeLaunchFrames() {
        let defaults = BrowserLaunchEnvironment.current.deviceDefaults
        guard let data = defaults.data(forKey: Self.launchFramesKey) else { return }
        defaults.removeObject(forKey: Self.launchFramesKey)
        launchFrames = (try? JSONDecoder().decode([UUID: LaunchFrame].self, from: data)) ?? [:]
    }

    /// Opens what the core says this launch opens: the windows the person
    /// left open, or first-run setup in front of them, which holds them back
    /// until it finishes. Private and Quick Windows are never restored.
    func openLaunchWindows(activation: BrowserMacWindowActivation = .key) {
        takeLaunchFrames()
        guard
            let plan = try? application.browser.core.query(LaunchWindows(environment: application.launchEnvironment))
        else {
            open(.initial, activation: activation)
            return
        }
        if let setup = plan.setup {
            heldLaunch = plan
            openOnboardingWindow(BrowserOnboardingRequest(entryPoint: setup), activation: activation)
            return
        }
        open(plan, activation: activation)
    }

    /// Opens the launch's windows back to front, each coming forward without
    /// focus, and the frontmost last, as the key window on the startup choice.
    /// After a launch that ended while it reopened its pages, the person first
    /// chooses whether to reopen them; if not, every window opens on the Start
    /// Page, and its tabs wait in the sidebar.
    private func open(
        _ plan: LaunchWindowPlan, activation: BrowserMacWindowActivation = .key,
        placing place: ((BrowserMacWindow) -> Void)? = nil, onStartupChoice: Bool = true
    ) {
        heldLaunch = nil
        // A launch setup held back opens on the tabs setup left, such as the
        // guide, rather than the startup choice.
        application.startupWindowID = onStartupChoice ? plan.startupWindowID : nil
        let reopens = !plan.quitWhileReopening || Self.reopensPagesAfterQuit()
        if !reopens { application.startPageWindowIDs = Set(plan.windowIDs) }
        // The core keeps that the pages are opening until they settle or the
        // person quits, so the next launch knows when this one ended while
        // they opened, and loads no tab again unless the person reopens them.
        _ = try? application.browser.core.send(BeginReopeningPages(reopens: reopens))
        let frames = launchFrames
        launchFrames = [:]
        for id in plan.windowIDs {
            let isStartup = id == plan.startupWindowID
            var placement = isStartup ? place : nil
            if placement == nil, let saved = frames[id],
                let screen = NSScreen.screens.first(where: { $0.frame == saved.screen })
            {
                placement = { window in
                    window.setFrame(window.constrainFrameRect(saved.frame, to: screen), display: false)
                }
            }
            open(.reopening(id), activation: isStartup ? activation : .background, placing: placement)
        }
        application.startPageWindowIDs = []
    }

    /// Asks whether to reopen the pages of the launch's windows, as macOS asks
    /// of an app that quit while it reopened its windows. True to reopen them.
    private static func reopensPagesAfterQuit() -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Crest quit unexpectedly while reopening your pages.")
        alert.informativeText = String(localized: "Do you want to try to reopen them?")
        alert.addButton(withTitle: String(localized: "Reopen"))
        alert.addButton(withTitle: String(localized: "Don’t Reopen"))
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - Actions - Browser windows

    /// Opens the browser window `request` names, or brings forward the one
    /// open under its identity, as `activation` says. With `showsItsTab`, one
    /// that opens shows the tab it holds, such as a page just put in it, even
    /// when it is the launch's startup window.
    func open(
        _ request: BrowserMacWindowRequest, activation: BrowserMacWindowActivation, showsItsTab: Bool = false,
        placing place: ((BrowserMacWindow) -> Void)? = nil
    ) {
        let kind = BrowserMacWindowKind.browsing(request)
        if let existing = controllers.first(where: { $0.kind.hasWindowModel && $0.windowID == request.id }) {
            existing.present(activation)
            return
        }
        guard let model = application.windowCoordinator.model(for: request) else { return }
        model.takeRequests(in: self, spaceAccess: application.spaceAccess)
        show(
            kind, id: request.id, closeGate: model.closeGate,
            cascadingFrom: NSApp.keyWindow.flatMap { browserWindowID(of: $0) == nil ? nil : $0 }, placing: place,
            activation: activation, content: { _ in application.browserWindowContent(model, showsItsTab: showsItsTab) },
            closed: { [weak self] controller in
                self?.browserWindowClosed(controller)
            })
        if request.extensionSpaceID != nil, isBrowserWindowOpen(request.id) { extensionWindowIDs.insert(request.id) }
    }

    /// Closes the window open for a window an extension asked for, which the
    /// extension closed.
    func closeExtensionWindow(_ id: UUID) {
        guard extensionWindowIDs.remove(id) != nil else { return }
        controllers.first { $0.kind.hasWindowModel && $0.windowID == id }?.window.closeAfterApproval()
    }

    /// The core forgets a window the person closed for the next launch, and
    /// keeps the ones still open once a quit was allowed. One open for a window
    /// an extension asked for takes the extension's window with it.
    private func browserWindowClosed(_ controller: BrowserMacWindowController) {
        forget(controller)
        application.windowCoordinator.closeWindow(controller.windowID)
        if extensionWindowIDs.remove(controller.windowID) != nil {
            engineHost.extensionWindowClosed(controller.windowID)
        }
    }

    // MARK: - Actions - Private window

    func openPrivateWindow() {
        guard !bringForwardOpenWindow(of: .private) else { return }
        let privatePages = application.privatePages
        // A Quick Window the private window's pages open, such as a sign-in
        // popup, finds its page and workspace through the registry.
        application.pagePoolRegistry.register(
            privatePages, browser: application.privateBrowser, for: privatePages.windowID)
        if privatePerformer == nil {
            let performer = BrowserMacActionPerformer(
                browser: application.privateBrowser, pages: privatePages, chrome: application.privateChrome,
                windows: self, spaceAccess: application.spaceAccess)
            performer.follow()
            privatePerformer = performer
        }
        show(
            .private, id: privatePages.windowID, closeGate: application.privateWindowCloseGate,
            content: { _ in application.privateWindowContent },
            closed: { [weak self] controller in self?.privateWindowClosed(controller) })
    }

    /// Opens `url` in a new tab of private browsing, whose window opens or
    /// comes forward.
    func openInPrivateWindow(_ url: URL) {
        openPrivateWindow()
        guard application.privateBrowser.openNewTab(url: url) != nil else { return }
        application.privatePages.select()
        application.privatePages.load(url)
    }

    /// Opens Settings at `destination` for `space`, in the browser window
    /// `windowID`.
    func openSettings(
        _ destination: BrowserSettingsDestination, for space: BrowserSpaceRuntimeAssignment, in windowID: UUID
    ) {
        application.openSettings(destination, for: space, in: windowID)
    }

    /// Closing the private window ends private browsing: its Quick Windows
    /// go with it, and the engine lets go of its profiles.
    private func privateWindowClosed(_ controller: BrowserMacWindowController) {
        forget(controller)
        for (id, quick) in quickWindows where quick.model.browser.isPrivateBrowsing {
            closeQuickWindowWithoutAsking(id)
        }
        let profiles = application.privateBrowser.spaceModels.map(\.profileID)
        application.pagePoolRegistry.unregister(application.privatePages, for: controller.windowID)
        application.closePrivateBrowsingWindow()
        engineHost.windowClosed(controller.windowID, releasingProfiles: profiles)
    }

    // MARK: - Actions - Quick Windows

    /// Opens a Quick Window for `request`, or brings forward the one already
    /// open for the same address in the same Space, and answers the window's
    /// identity, or nil when none could open. With `source`, the app another
    /// app's link came from, it opens over the window the person is in there.
    @discardableResult
    func openQuickWindow(_ request: BrowserQuickWindowRequest, over source: BrowserQuickWindowSourceApp? = nil)
        -> UUID?
    {
        if let existing = quickWindows.first(where: { $0.value.request.value == request }),
            let controller = controller(.quick, id: existing.key)
        {
            // A link another app hands Crest again opens where the person is
            // now, which may be another display or another app.
            if let source { BrowserQuickWindowGeometryHostView.move(controller.window, over: source) }
            quickWindows[existing.key]?.source = source
            controller.present(.key)
            source?.keepBehind(shellWindows(apartFrom: controller.window))
            return existing.key
        }
        guard
            let context = BrowserQuickWindowBrowsingContext(
                for: request, browser: application.browser, pages: application.pages,
                pagePoolRegistry: application.pagePoolRegistry),
            let space = context.browser.spaceModel(matching: request.assignment),
            !application.spaceAccess.isLocked(space)
        else {
            if let pageID = request.openedPageID {
                DiagnosticLog.popups.notice("No window hosts the Quick Window for popup page \(pageID.uuidString)")
            }
            return nil
        }
        let current = QuickRequest(request)
        let model = BrowserQuickWindowModel(
            request: request, browser: context.browser, pages: context.pages, spaceAccess: application.spaceAccess,
            supportsLivePagePromotion: context.supportsLivePagePromotion,
            preferences: .production(core: context.browser.core),
            requestLifecycle: BrowserQuickWindowRequestLifecycle(
                isCurrent: { [weak current] in current?.value.hasSamePresentationIdentity(as: $0) == true },
                replace: { [weak current] expected, revised in
                    guard let current, current.value.hasSamePresentationIdentity(as: expected) else { return false }
                    current.value = revised
                    return true
                }))
        let chrome = BrowserChromeState(sidebarIsPresented: false)
        let quickWindow = QuickWindow(
            model: model, request: current, chrome: chrome,
            performer: BrowserMacQuickWindowActionPerformer(
                id: request.id, model: model, pages: context.pages, chrome: chrome, windows: self,
                spaceAccess: application.spaceAccess),
            source: source)
        quickWindows[request.id] = quickWindow
        // Notices from the page's services reach the Quick Window while it is
        // key, as they reach a browser window.
        BrowserNoticeCenter.shared.register(quickWindow.chrome.notices) { [weak self] in
            self?.quickWindow(request.id)?.isKeyWindow == true
        }
        show(
            .quick, id: request.id, closeGate: model.closeGate,
            // Over the page it came from, or where the person is in the app
            // `source`, before it shows: a Quick Window placed once it showed
            // appeared at the screen's centre and jumped there.
            placing: { [application] window in
                BrowserQuickWindowGeometryHostView.place(
                    window, from: request.targetWindowID, over: source,
                    pagePoolRegistry: application.pagePoolRegistry)
            },
            content: { window in
                BrowserQuickWindowWindowSurface(
                    model: model, spaceAccess: application.spaceAccess, pagePoolRegistry: application.pagePoolRegistry,
                    // The content closes the window only when the window is
                    // done, which a person's close waiting on the page, or a
                    // refused one, never holds back.
                    dismiss: { [weak self] in self?.closeQuickWindowWithoutAsking(request.id) },
                    openBrowserWindow: { [weak self] in
                        self?.showBrowserWindow(for: context.browser, copying: request.targetWindowID)
                    },
                    source: source
                )
                .overlay { BrowserNoticeLayer(notices: quickWindow.chrome.notices) }
                .modifier(BrowserChromeAppearancePersistence())
                .environment(application.softwareUpdates)
                .environment(\.browserSiteControlAnchor, application.siteControlAnchor)
                // Open Location in a key Quick Window asks its own chrome,
                // which the window answers by focusing its address field.
                .environment(quickWindow.chrome)
                .modifier(QuickWindowTitle(model: model, request: current, window: window))
            },
            closed: { [weak self] controller in self?.quickWindowClosed(controller) })
        if let source, let window = controller(.quick, id: request.id)?.window {
            source.keepBehind(shellWindows(apartFrom: window))
        }
        return request.id
    }

    /// Keeps the page in the window the core names, which shows it: one already
    /// showing the chosen Space first. When the Quick Window's own window has
    /// closed and no other is open, a window opens to take the page.
    @discardableResult
    func promoteQuickWindow(_ id: UUID, to assignment: BrowserSpaceRuntimeAssignment) -> Bool {
        guard let quick = quickWindows[id] else { return false }
        let source = quick.model.browser
        let coordinator = application.windowCoordinator
        let placement: ReopenedWindow
        do {
            placement = try source.core.query(
                WindowForKeptPage(
                    spaceID: assignment.spaceID, fromWindowID: source.windowID,
                    windowIDs: application.stackedWindowIDs))
        } catch {
            DiagnosticLog.popups.error("Could not resolve the Quick Window destination: \(error)")
            return false
        }
        // A window that opens for the page takes it before it shows.
        let request = BrowserMacWindowRequest.reopening(placement.windowID)
        let window =
            placement.opensWindow ? coordinator.model(for: request) : coordinator.existingModel(for: request.id)
        let target = window.flatMap {
            $0.browser.family === source.family && $0.browser.spaceModel(matching: assignment) != nil ? $0 : nil
        }
        let destination = target.map {
            BrowserQuickWindowBrowsingContext(browser: $0.browser, pages: $0.pages, supportsLivePagePromotion: true)
        }
        guard quick.model.promote(to: assignment, in: destination) else {
            if placement.opensWindow { coordinator.closeWindow(request.id) }
            return false
        }
        if placement.opensWindow {
            open(request, activation: .key, showsItsTab: true)
        } else {
            showBrowserWindow(for: destination?.browser ?? source, copying: quick.request.value.targetWindowID)
        }
        closeQuickWindowWithoutAsking(id)
        return true
    }

    /// Brings forward the window that shows what a Quick Window left in
    /// `browser`, or opens one when none is open. Private pages have a window
    /// of their own and never open an ordinary one.
    private func showBrowserWindow(for browser: BrowserStore, copying sourceWindowID: UUID?) {
        guard !browser.isPrivateBrowsing else {
            openPrivateWindow()
            return
        }
        guard !application.windowCoordinator.activateExistingWindow(for: browser) else { return }
        open(.normal(sourceWindowID: sourceWindowID), activation: .key)
    }

    /// The Quick Window named `id`, while it is open.
    func quickWindow(_ id: UUID) -> NSWindow? {
        controller(.quick, id: id)?.window
    }

    /// Closes the Quick Window named `id` without asking its page: what it
    /// was open for is over.
    func closeQuickWindowWithoutAsking(_ id: UUID) {
        controller(.quick, id: id)?.window.closeAfterApproval()
    }

    /// Closes every Quick Window without asking, as a quit the core allowed
    /// archives them.
    func closeQuickWindowsWithoutAsking() {
        for id in Array(quickWindows.keys) { closeQuickWindowWithoutAsking(id) }
    }

    /// A Quick Window that another app's link opened, closed while the
    /// person is still in it, gives that app the focus back. One whose page
    /// moved into a Space, or closed once the person moved on to another
    /// window or app, leaves them where they are.
    private func quickWindowClosed(_ controller: BrowserMacWindowController) {
        forget(controller)
        let quickWindow = quickWindows.removeValue(forKey: controller.windowID)
        if let quickWindow, let source = quickWindow.source, !quickWindow.model.wasPromoted, NSApp.isActive,
            controller.window.isKeyWindow
        {
            source.takeFocusBack()
        }
        quickWindow?.model.releaseForDismissal()
        engineHost.windowClosed(controller.windowID, releasingProfiles: [])
    }

    /// Keeps the shell's windows behind the window the person is in in
    /// `source`, before a Quick Window for that app's link is made: bringing
    /// Crest forward for the link can bring a Crest window over that app, and
    /// only the Quick Window shows there. Waiting for the Quick Window left it
    /// showing over the app while it was made.
    func keepWindowsBehind(_ source: BrowserQuickWindowSourceApp) {
        source.keepBehind(shellWindows(apartFrom: nil))
    }

    /// The shell's other windows on screen, front to back, which a Quick
    /// Window that opens over another app keeps behind that app's window. A
    /// window in full screen keeps its own Space.
    private func shellWindows(apartFrom quickWindow: NSWindow?) -> [NSWindow] {
        NSApp.orderedWindows.filter { window in
            window !== quickWindow && window.isVisible && !window.styleMask.contains(.fullScreen)
                && controllers.contains { $0.window === window }
        }
    }

    // MARK: - Actions - Setup

    /// Opens setup for `request`. Asking again brings its current draft
    /// forward.
    func openOnboardingWindow(_ request: BrowserOnboardingRequest, activation: BrowserMacWindowActivation = .key) {
        guard !bringForwardOpenWindow(of: .setup) else { return }
        let source = activeWindowModel
        show(
            .setup, activation: activation,
            content: { window in
                BrowserOnboardingWindow(
                    request: request, browser: source?.browser ?? application.browser,
                    cloudSync: application.cloudSync, progress: application.onboardingProgress,
                    spaceAccess: application.spaceAccess, extensionInstaller: engineHost.importedExtensionInstaller,
                    closeWindow: { [weak window] in window?.close() },
                    openBrowser: { [weak self, weak window] handingOver in
                        self?.handOff(from: window, after: source?.id, handingOver: handingOver)
                    })
            },
            closed: { [weak self] controller in self?.forget(controller) })
    }

    /// Setup finished and hands over to Crest: the window it was opened from
    /// comes forward, or the launch it held back opens, or else a new browser
    /// window. A window that opens takes over `setup`'s frame, on the tab
    /// setup left it on rather than the startup choice: the guide. Crest
    /// comes in behind setup and draws there first; once the guide is on
    /// screen in it, `handingOver` moves setup's preview into the window's
    /// place as setup fades away over it and closes, so the preview becomes
    /// the window without a flash or a page arriving late.
    private func handOff(from setup: NSWindow?, after sourceWindowID: UUID?, handingOver: @escaping () -> Void) {
        let guides = BrowserGettingStartedView.presentations
        let place: ((BrowserMacWindow) -> Void)? = setup.map { setup in { $0.setFrame(setup.frame, display: false) } }
        if let sourceWindowID,
            let source = controllers.first(where: { $0.kind.hasWindowModel && $0.windowID == sourceWindowID })
        {
            source.present(.background)
        } else if let heldLaunch {
            open(heldLaunch, activation: .background, placing: place, onStartupChoice: false)
        } else {
            open(.normal(sourceWindowID: nil), activation: .background, placing: place)
        }
        guard let setup else {
            handingOver()
            return
        }
        // Behind setup whichever window is key, so Crest draws out of sight.
        frontmostBrowserWindow()?.order(.below, relativeTo: setup.windowNumber)
        Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            let deadline = clock.now + BrowserMacWindowsMetrics.handOffGuideWait
            while BrowserGettingStartedView.presentations == guides, clock.now < deadline {
                try? await Task.sleep(for: BrowserMacWindowsMetrics.handOffPoll)
            }
            try? await Task.sleep(for: BrowserMacWindowsMetrics.handOffDraw)
            handingOver()
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = BrowserMacWindowsMetrics.handOffFade
                setup.animator().alphaValue = 0
            }
            setup.close()
            self?.frontmostBrowserWindow()?.makeKeyAndOrderFront(nil)
        }
    }

    /// The browser window in front of the others, if any is open.
    private func frontmostBrowserWindow() -> NSWindow? {
        NSApp.orderedWindows.first { window in
            window.isVisible && controllers.contains { $0.kind.hasWindowModel && $0.window === window }
        }
    }

    // MARK: - Actions - Presenting

    /// Opens a window of `kind` under `id` showing `content`, which opens
    /// other windows through these, places it cascading from `source`, or
    /// where `place` puts it, and brings it forward as `activation` says.
    /// `closed` says what goes with it. A window is placed before it shows,
    /// so it appears once, where it stays.
    private func show<Content: View>(
        _ kind: BrowserMacWindowKind, id: UUID = UUID(), closeGate: BrowserWindowCloseGate? = nil,
        cascadingFrom source: NSWindow? = nil, placing place: ((BrowserMacWindow) -> Void)? = nil,
        activation: BrowserMacWindowActivation = .key,
        content: (BrowserMacWindow) -> Content, closed: @escaping @MainActor (BrowserMacWindowController) -> Void
    ) {
        let controller = BrowserMacWindowController(
            kind: kind, windowID: id, closeGate: closeGate,
            content: { window in
                content(window)
                    .environment(\.browserMacWindows, self)
                    .environment(\.browserShortcuts, application.shortcuts)
            }, closed: closed)
        controllers.append(controller)
        controller.place(cascadingFrom: source)
        place?(controller.window)
        controller.present(activation)
    }

    // MARK: - Mutators

    private func forget(_ controller: BrowserMacWindowController) {
        controllers.removeAll { $0 === controller }
    }
}

enum BrowserMacWindowsMetrics {
    /// How long setup waits at most for the guide to come on screen behind
    /// it, how often it looks, the frames the guide takes to draw once it is
    /// there, and how long setup takes to fade away over it.
    static let handOffGuideWait = Duration.milliseconds(1500)
    static let handOffPoll = Duration.milliseconds(30)
    static let handOffDraw = Duration.milliseconds(80)
    /// Setup fading into Crest as its preview moves into the window's place.
    static let handOffFade = CrestMotion.onboardingHandOverTransition
}
