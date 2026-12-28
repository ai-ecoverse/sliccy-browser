import AppKit
import SwiftUI

/// What one command does in the Mac shell: whether it can do it now, what the
/// menu bar calls it and whether it checks it when that follows the window,
/// and what it runs. Each command the core names has exactly one, which the
/// menu bar, its keys and the command palette all run. The core says what a
/// window's contents allow; a command here says what the page and its engine
/// can do.
@MainActor
struct BrowserMacCommand {
    // MARK: - Static Variables

    static let newWindow = BrowserMacCommand(
        .newWindow, withoutWindow: .always { $0.open(.normal(sourceWindowID: nil), activation: .key) },
        run: { $0.openNewWindow() })
    static let newBlankWindow = BrowserMacCommand(.newBlankWindow) { $0.openBlankWindow() }
    static let newTab = BrowserMacCommand(.newTab) { $0.openNewTab() }
    static let openLocation = BrowserMacCommand(
        .openLocation, withoutWindow: .opensLocationInKeyQuickWindow, run: { $0.openLocation() })
    static let openFile = BrowserMacCommand(
        .openFile, needs: .window(.localFiles),
        run: { $0.openFile() })
    static let newQuickWindow = BrowserMacCommand(
        .newQuickWindow, withoutWindow: .opensQuickWindowBesideKeyQuickWindow, run: { $0.openQuickWindow() })
    static let newPrivateWindow = BrowserMacCommand(
        .newPrivateWindow, withoutWindow: .always { $0.openPrivateWindow() },
        run: { $0.openPrivateWindow() })
    static let closeTabOrWindow = BrowserMacCommand(
        throughCore: .closeTabOrWindow, showsPage: false, withoutWindow: .closesPaletteOrShellWindow)
    static let closeWindow = BrowserMacCommand(
        .closeWindow, withoutWindow: .closesShellWindow, run: { $0.closeKeyWindow() })
    static let back = BrowserMacCommand(
        .back, isAvailable: { $0.commandPage?.live.canGoBack == true },
        run: { $0.commandPage?.goBack() })
    static let forward = BrowserMacCommand(
        .forward, isAvailable: { $0.commandPage?.live.canGoForward == true },
        run: { $0.commandPage?.goForward() })
    static let reloadPage = BrowserMacCommand(.reloadPage) { $0.reload(.standard) }
    static let stopLoading = BrowserMacCommand(
        .stopLoading, isAvailable: { $0.commandPage?.live.isLoading == true },
        run: { $0.commandPage?.stopLoading() })
    static let reloadOrStop = BrowserMacCommand(
        .reloadOrStop, title: { $0.reloadOrStopCommand.title }, run: { $0.perform($0.reloadOrStopCommand) })
    static let reloadFromOrigin = BrowserMacCommand(.reloadFromOrigin) { $0.reload(.fromOrigin) }
    static let toggleSelectedTabPinned = BrowserMacCommand(
        .toggleSelectedTabPinned, isAvailable: { !$0.pinsAreFullForShownTab },
        explainsRefusal: { $0.pinsAreFullForShownTab },
        title: { $0.pinsAreFullForShownTab ? "Pinned Tabs Is Full" : nil },
        run: { $0.toggleSelectedTabPinned() })
    static let toggleSelectedTabSaved = BrowserMacCommand(throughCore: .toggleSelectedTabSaved)
    static let returnToSavedAddress = BrowserMacCommand(
        .returnToSavedAddress, isAvailable: { $0.browser.shownTab?.isAwayFromSavedAddress == true },
        run: { $0.returnSelectedTabToSavedAddress() })
    static let duplicateTab = BrowserMacCommand(throughCore: .duplicateTab)
    static let reopenClosedTab = BrowserMacCommand(throughCore: .reopenClosedTab)
    static let clearOtherTabs = BrowserMacCommand(throughCore: .clearOtherTabs, showsPage: false)
    static let clearAllTabs = BrowserMacCommand(throughCore: .clearAllTabs, showsPage: false)
    static let archiveTab = BrowserMacCommand(throughCore: .archiveTab, showsPage: false)
    static let previousTab = BrowserMacCommand(throughCore: .previousTab)
    static let nextTab = BrowserMacCommand(throughCore: .nextTab)
    static let mostRecentTab = BrowserMacCommand(throughCore: .mostRecentTab)
    static let mostRecentTabBackward = BrowserMacCommand(throughCore: .mostRecentTabBackward)
    static let splitWithNextTab = BrowserMacCommand(throughCore: .splitWithNextTab)
    static let focusNextSplitCard = BrowserMacCommand(throughCore: .focusNextSplitCard)
    static let focusPreviousSplitCard = BrowserMacCommand(throughCore: .focusPreviousSplitCard)
    static let removeTabFromSplit = BrowserMacCommand(throughCore: .removeTabFromSplit)
    static let separateSplitTabs = BrowserMacCommand(throughCore: .separateSplitTabs)
    static let moveSplitCardLeft = BrowserMacCommand(
        throughCore: .moveSplitCardLeft, showsPage: false, isAvailable: { $0.canMoveFocusedSplitCard(.left) })
    static let moveSplitCardRight = BrowserMacCommand(
        throughCore: .moveSplitCardRight, showsPage: false, isAvailable: { $0.canMoveFocusedSplitCard(.right) })
    static let previousSpace = BrowserMacCommand(.previousSpace) { $0.selectPreviousSpace() }
    static let nextSpace = BrowserMacCommand(.nextSpace) { $0.selectNextSpace() }
    static let toggleReaderMode = BrowserMacCommand(
        .toggleReaderMode, needs: .shownPage(.reader),
        isAvailable: { $0.shownPage?.readerModeState.canToggle == true },
        title: { ($0.shownPage?.readerModeState ?? .unavailable).actionTitle },
        run: { $0.shownPage?.toggleReaderMode() })
    static let toggleContentBlocking = BrowserMacCommand(
        .toggleContentBlocking, needs: .window(.contentBlocking),
        isAvailable: { $0.siteContentBlocking != nil },
        title: { $0.contentBlockingActionTitle }, run: { $0.toggleContentBlocking() })
    static let blockElement = BrowserMacCommand(
        .blockElement, needs: .window(.contentBlocking),
        isAvailable: { $0.commandPageShowsSite && $0.browser.core.state.filterLists.level.blocksContent },
        run: { $0.blockElement() })
    static let showBlockedElements = BrowserMacCommand(
        .showBlockedElements, needs: .window(.contentBlocking),
        isAvailable: { $0.commandPageBlockedElements.exist },
        run: { $0.showBlockedElements() })
    static let findInPage = BrowserMacCommand(
        .findInPage, isAvailable: { $0.canFind },
        run: { $0.presentFind() })
    static let findNext = BrowserMacCommand(
        .findNext, needs: .commandPage(.find), isAvailable: { $0.commandPage?.canFindAgain == true },
        run: { $0.commandPage?.findAgain(.forward) })
    static let findPrevious = BrowserMacCommand(
        .findPrevious, needs: .commandPage(.find), isAvailable: { $0.commandPage?.canFindAgain == true },
        run: { $0.commandPage?.findAgain(.backward) })
    static let zoomIn = BrowserMacCommand(
        .zoomIn, needs: .commandPage(.zoom), isAvailable: { $0.zoomsWithWindow }, run: { $0.zoomIn() })
    static let zoomOut = BrowserMacCommand(
        .zoomOut, needs: .commandPage(.zoom), isAvailable: { $0.zoomsWithWindow }, run: { $0.zoomOut() })
    static let actualSize = BrowserMacCommand(
        .actualSize, needs: .commandPage(.zoom), isAvailable: { $0.zoomsWithWindow }, run: { $0.resetZoom() })
    static let copyPageLink = BrowserMacCommand(
        .copyPageLink, isAvailable: { $0.hasCommandPage },
        run: { $0.copyPageLink() })
    static let copyPageLinkAsMarkdown = BrowserMacCommand(
        .copyPageLinkAsMarkdown, isAvailable: { $0.hasCommandPage },
        run: { $0.copyPageLinkAsMarkdown() })
    static let copyPageTitle = BrowserMacCommand(
        .copyPageTitle, isAvailable: { $0.commandPage?.live.title.isEmpty == false },
        run: { $0.copyPageTitle() })
    static let showPageQRCode = BrowserMacCommand(
        .showPageQRCode, isAvailable: { $0.commandPage?.linkToCopy != nil },
        run: { $0.showPageQRCode() })
    static let showSiteControls = BrowserMacCommand(
        .showSiteControls, isAvailable: { $0.commandPage?.live.displayURL != nil },
        run: { $0.showSiteControls() })
    static let openPageInPrivateWindow = BrowserMacCommand(
        .openPageInPrivateWindow,
        isAvailable: { $0.hasCommandPage && !$0.browser.isPrivateBrowsing && $0.windows != nil },
        run: { $0.openPageInPrivateWindow() })
    static let sharePage = BrowserMacCommand(
        .sharePage, isAvailable: { $0.hasCommandPage },
        run: { $0.sharePage() })
    static let exportPDF = BrowserMacCommand(
        .exportPDF, needs: .commandPage(.pdf),
        run: { $0.commandPage?.exportPDF() })
    static let saveWebArchive = BrowserMacCommand(
        .saveWebArchive, needs: .commandPage(.webArchive),
        run: { $0.commandPage?.exportWebArchive() })
    static let printPage = BrowserMacCommand(
        .printPage, needs: .commandPage(.print),
        run: { $0.commandPage?.printPage() })
    static let capturePage = BrowserMacCommand(
        .capturePage, isAvailable: { $0.commandPage?.canCapture == true },
        isOn: { $0.commandPage?.isRegionCapturePresented == true },
        run: { $0.commandPage?.toggleRegionCapture() })
    static let clearSiteCookies = BrowserMacCommand(
        .clearSiteCookies, isAvailable: { $0.commandPageShowsSite },
        run: { $0.clearCommandPageSiteData(.siteData) })
    static let clearSiteCache = BrowserMacCommand(
        .clearSiteCache, isAvailable: { $0.commandPageShowsSite },
        run: { $0.clearCommandPageSiteData(.cache) })
    static let toggleSidebar = BrowserMacCommand(
        .toggleSidebar, isAvailable: { $0.layoutHasSidebar }, title: { $0.sidebarToggleAction.title },
        run: { $0.toggleSidebar() })
    static let togglePageOnly = BrowserMacCommand(
        .togglePageOnly, isOn: { $0.chrome.showsPageOnly }, run: { $0.togglePageOnly() })
    static let collapseAllFolders = BrowserMacCommand(
        .collapseAllFolders, isAvailable: { $0.canCollapseAllFolders }, run: { $0.collapseAllFolders() })
    static let showHistory = BrowserMacCommand(
        .showHistory, isOn: { $0.showsUtility(.history) }, run: { $0.chrome.toggleUtility(.history) })
    static let showSpaces = BrowserMacCommand(.showSpaces) { $0.showSpaceManager() }
    static let customizeLayout = BrowserMacCommand(
        .customizeLayout, isOn: { $0.chrome.layoutEditor != nil },
        withoutWindow: .always { $0.actionsBringingBrowserWindowForward()?.toggleLayoutEditor() },
        run: { $0.toggleLayoutEditor() })
    static let toggleLibrary = BrowserMacCommand(
        .toggleLibrary, isOn: { $0.chrome.utilityPresentation.surface != nil },
        run: { $0.chrome.utilityPresentation.toggleLibrary() })
    static let showArchive = BrowserMacCommand(
        .showArchive, isOn: { $0.showsUtility(.archive) }, run: { $0.chrome.toggleUtility(.archive) })
    static let showDownloads = BrowserMacCommand(
        .showDownloads, needs: .window(.downloads),
        isOn: { $0.showsUtility(.downloads) }, run: { $0.chrome.toggleUtility(.downloads) })
    static let showWebInspector = BrowserMacCommand(
        .showWebInspector, needs: .shownPage(.inspector),
        run: { _ = $0.shownPage?.showWebInspector() })
    static let toggleTranslationToolbar = BrowserMacCommand(
        .toggleTranslationToolbar, needs: .shownPage(.translation),
        isAvailable: { $0.shownPage?.readerModeState.isActive != true },
        isOn: { $0.shownPage?.translation.showsToolbar == true },
        run: { actions in
            guard let page = actions.shownPage, !page.readerModeState.isActive else { return }
            page.translation.toggleToolbarVisibility()
        })
    static let toggleDeveloperToolbar = BrowserMacCommand(
        .toggleDeveloperToolbar, runsInQuickWindow: false, isAvailable: { $0.pages.hasActivePage },
        isOn: { $0.pages.activePage?.isDeveloperModeEnabled == true },
        run: { actions in
            guard let page = actions.pages.activePage else { return }
            page.setDeveloperToolbarVisible(!page.isDeveloperModeEnabled)
        })
    static let openNextExtension = BrowserMacCommand(
        .openNextExtension, isAvailable: { $0.canOpenNextExtension },
        withoutWindow: .opensNextExtensionOverKeyPopup, run: { $0.openNextExtension() })
    static let listExtensions = BrowserMacCommand(
        .listExtensions, isAvailable: { $0.canListExtensions }, run: { $0.listExtensions() })
    static let openSettings = BrowserMacCommand(.openSettings) { $0.openSettings() }
    /// ⌘1–⌘9 and ⌃1–⌃9: the stop or Space the core says the number leads to now.
    static let selectNumbered = BrowserMacCommand(
        .selectNumbered, isAvailable: { actions, command in actions.numberedSelections[command] != nil },
        run: { actions, command in
            guard let selection = actions.numberedSelections[command] else { return }
            actions.select(selection)
        })

    /// Every command the Mac shell runs, one for each kind the core names.
    static let all = [
        newWindow, newBlankWindow, newTab, openLocation, openFile, newQuickWindow, newPrivateWindow, closeTabOrWindow,
        closeWindow,
        back, forward, reloadPage, stopLoading, reloadOrStop, reloadFromOrigin, toggleSelectedTabPinned,
        toggleSelectedTabSaved, returnToSavedAddress, duplicateTab,
        reopenClosedTab,
        clearOtherTabs, clearAllTabs, archiveTab, previousTab, nextTab, mostRecentTab, mostRecentTabBackward,
        splitWithNextTab, focusNextSplitCard,
        focusPreviousSplitCard, removeTabFromSplit, separateSplitTabs, moveSplitCardLeft, moveSplitCardRight,
        previousSpace, nextSpace,
        toggleReaderMode, toggleContentBlocking, blockElement, showBlockedElements,
        findInPage, findNext, findPrevious, zoomIn, zoomOut,
        actualSize,
        copyPageLink,
        copyPageLinkAsMarkdown, copyPageTitle, showPageQRCode, showSiteControls,
        openPageInPrivateWindow,
        sharePage, exportPDF, saveWebArchive, printPage, capturePage, clearSiteCookies, clearSiteCache,
        toggleSidebar, togglePageOnly, collapseAllFolders, toggleLibrary, showHistory, showArchive,
        showDownloads,
        showWebInspector,
        toggleTranslationToolbar, toggleDeveloperToolbar, openNextExtension, listExtensions, selectNumbered,
        showSpaces, customizeLayout, openSettings,
    ]

    /// Each command by the kind it runs, which the menu bar looks up for every
    /// item it validates.
    private static let byKind = Dictionary(uniqueKeysWithValues: all.map { ($0.kind, $0) })

    // MARK: - Variables

    /// The kind of command this runs.
    let kind: BrowserCommand.Kinds

    /// What the command needs of its page's engine, or nil where the core
    /// names all it needs, or it needs nothing.
    private let needs: BrowserMacEngineNeed?

    /// Whether the page allows the command now, on an engine that does what
    /// it needs.
    private let allows: @MainActor (BrowserCommandActions, BrowserCommand) -> Bool

    /// Whether the command's keys run it even though it can't do its work
    /// now, so the core's refusal tells the person why.
    let explainsRefusal: @MainActor (BrowserCommandActions) -> Bool

    /// What the menu bar calls the command now, or nil for its own title.
    let title: @MainActor (BrowserCommandActions) -> LocalizedStringResource?

    /// Whether what the command shows or hides is showing, or nil for a command
    /// the menu bar never checks.
    let isOn: @MainActor (BrowserCommandActions) -> Bool?

    /// Runs the command in a window.
    let run: @MainActor (BrowserCommandActions, BrowserCommand) -> Void

    /// What the command does while no browser window is key, or nil for a
    /// command that needs one.
    let withoutWindow: BrowserMacWindowlessCommand?

    /// Whether a key Quick Window runs the command on its own page, when the
    /// command acts on a page at all.
    let runsInQuickWindow: Bool

    // MARK: - Initializers

    /// A command the core runs. The window shows the page the command leaves
    /// it on at once when `showsPage`; one that closes tabs asks their pages
    /// first, and the window follows once they are gone.
    private init(
        throughCore kind: BrowserCommand.Kinds,
        showsPage: Bool = true,
        isAvailable: @escaping @MainActor (BrowserCommandActions) -> Bool = { _ in true },
        withoutWindow: BrowserMacWindowlessCommand? = nil
    ) {
        self.init(
            kind, isAvailable: { actions, _ in isAvailable(actions) }, withoutWindow: withoutWindow,
            run: { $0.performThroughCore($1, showsPage: showsPage) })
    }

    private init(
        _ kind: BrowserCommand.Kinds,
        needs: BrowserMacEngineNeed? = nil,
        runsInQuickWindow: Bool = true,
        isAvailable: @escaping @MainActor (BrowserCommandActions) -> Bool = { _ in true },
        explainsRefusal: @escaping @MainActor (BrowserCommandActions) -> Bool = { _ in false },
        title: @escaping @MainActor (BrowserCommandActions) -> LocalizedStringResource? = { _ in nil },
        isOn: @escaping @MainActor (BrowserCommandActions) -> Bool? = { _ in nil },
        withoutWindow: BrowserMacWindowlessCommand? = nil,
        run: @escaping @MainActor (BrowserCommandActions) -> Void
    ) {
        self.init(
            kind, needs: needs, runsInQuickWindow: runsInQuickWindow,
            isAvailable: { actions, _ in isAvailable(actions) }, explainsRefusal: explainsRefusal,
            title: title, isOn: isOn, withoutWindow: withoutWindow, run: { actions, _ in run(actions) })
    }

    private init(
        _ kind: BrowserCommand.Kinds,
        needs: BrowserMacEngineNeed? = nil,
        runsInQuickWindow: Bool = true,
        isAvailable: @escaping @MainActor (BrowserCommandActions, BrowserCommand) -> Bool,
        explainsRefusal: @escaping @MainActor (BrowserCommandActions) -> Bool = { _ in false },
        title: @escaping @MainActor (BrowserCommandActions) -> LocalizedStringResource? = { _ in nil },
        isOn: @escaping @MainActor (BrowserCommandActions) -> Bool? = { _ in nil },
        withoutWindow: BrowserMacWindowlessCommand? = nil,
        run: @escaping @MainActor (BrowserCommandActions, BrowserCommand) -> Void
    ) {
        self.kind = kind
        self.needs = needs
        self.runsInQuickWindow = runsInQuickWindow
        self.allows = isAvailable
        self.explainsRefusal = explainsRefusal
        self.title = title
        self.isOn = isOn
        self.withoutWindow = withoutWindow
        self.run = run
    }

    // MARK: - Actions - Availability

    /// Whether the window can run `command`, one of this kind, now, as far as
    /// the page and its engine go.
    func isAvailable(_ command: BrowserCommand, in actions: BrowserCommandActions) -> Bool {
        needs?.isMet(actions) != false && allows(actions, command)
    }

    /// Whether the engine of the page `command` acts on ever runs it, so that
    /// where it can't run now, that may pass.
    func isInEngine(_ command: BrowserCommand, in actions: BrowserCommandActions) -> Bool {
        (needs ?? command.requiredCapability.map(BrowserMacEngineNeed.commandPage))?.isInEngine(actions) != false
    }

    // MARK: - Actions - Lookup

    /// What `command` does in the Mac shell, or nil for a kind of command the
    /// shell does not run, which it then never offers.
    static func of(_ command: BrowserCommand) -> BrowserMacCommand? {
        byKind[command.kind]
    }

    /// Whether `command` runs on the page in front, a key Quick Window's page
    /// included.
    static func runsOnPageInFront(_ command: BrowserCommand) -> Bool {
        command.actsOnPage && of(command)?.runsInQuickWindow == true
    }
}

/// What a command does while no browser window is key: a new window opens
/// from nothing, and a window the shell opened, such as a Quick Window or
/// setup, closes itself.
@MainActor
struct BrowserMacWindowlessCommand {
    // MARK: - Static Variables

    /// Closes the key window when it is one the shell opened.
    static let closesShellWindow = BrowserMacWindowlessCommand(
        isAvailable: { $0.isShellWindowKey }, run: { _ in NSApp.keyWindow?.performClose(nil) })
    /// Puts away the palette open in the key Quick Window, as Close does in a
    /// browser window, or else closes the key window as above.
    static let closesPaletteOrShellWindow = BrowserMacWindowlessCommand(
        isAvailable: closesShellWindow.isAvailable,
        run: { if !$0.dismissKeyQuickWindowPalette() { closesShellWindow.run($0) } })
    /// Opens an empty Quick Window beside the key one, in its Space.
    static let opensQuickWindowBesideKeyQuickWindow = BrowserMacWindowlessCommand(
        isAvailable: { $0.isQuickWindowKey }, run: { $0.openQuickWindowBesideKeyQuickWindow() })
    /// Opens the next extension's popup over the window the key popup hangs
    /// from: the popup hands Crest the keys its document leaves.
    static let opensNextExtensionOverKeyPopup = BrowserMacWindowlessCommand(
        isAvailable: { $0.keyChildParentPageActions?.canOpenNextExtension == true },
        run: { $0.keyChildParentPageActions?.openNextExtension() })
    /// Opens the key Quick Window's palette from its address field, as Open
    /// Location does over a page, when the Quick Window has none yet.
    static let opensLocationInKeyQuickWindow = BrowserMacWindowlessCommand(
        isAvailable: { $0.isQuickWindowKey }, run: { $0.openLocationInKeyQuickWindow() })

    // MARK: - Variables

    /// Whether the shell's windows can run it now.
    let isAvailable: @MainActor (BrowserMacWindows) -> Bool

    /// Runs it with the shell's windows.
    let run: @MainActor (BrowserMacWindows) -> Void

    // MARK: - Initializers

    /// A command that always runs with the shell's windows.
    static func always(_ run: @escaping @MainActor (BrowserMacWindows) -> Void) -> BrowserMacWindowlessCommand {
        BrowserMacWindowlessCommand(isAvailable: { _ in true }, run: run)
    }
}
