import AppKit

// MARK: - Types

struct BrowserNativeWindowChromeSnapshot {
    let styleMask: NSWindow.StyleMask
    let titlebarAppearsTransparent: Bool
    let titleVisibility: NSWindow.TitleVisibility
    let titlebarSeparatorStyle: NSTitlebarSeparatorStyle
    let toolbar: NSToolbar?
    let toolbarStyle: NSWindow.ToolbarStyle
    let contentFrameClipsToBounds: Bool
    let buttonVisibility: [(NSWindow.ButtonType, Bool)]
}

/// Styles the window that shows Crest's chrome, which acts as the window's
/// title bar: the title bar is transparent and shows no title, and the
/// window's own controls sit on the sidebar.
///
/// In fullscreen the title bar slides down over the page with the menu bar,
/// so there it is the system's standard one while it is revealed, from the
/// moment the window is fullscreen until it starts to leave. Hidden, it stays
/// transparent: WebKit pages keep the scroll edge effect they took from the
/// windowed title bar, which an opaque title bar draws as a band across the
/// top of every page. Neither writes the fullscreen bit of the style mask,
/// which AppKit owns during its transitions.
///
/// The window's toolbar only holds the title bar's metrics, so it shows only
/// outside fullscreen, whoever shows it. AppKit keeps a fullscreen window's
/// visible toolbar on screen once the title bar has revealed, and an empty one
/// would stay behind as a bar across the top of the window.
@MainActor
final class BrowserNativeWindowControlsHostView: NSView {
    // MARK: - Static Variables

    /// The standard window buttons the chrome hides, shows and moves.
    static let buttonTypes: [NSWindow.ButtonType] = [
        .closeButton,
        .miniaturizeButton,
        .zoomButton,
    ]

    // MARK: - Variables

    private var originalChrome: BrowserNativeWindowChromeSnapshot?
    private var chromeToolbar: BrowserChromeToolbar?
    /// Follows the toolbar's visibility, which SwiftUI's bar appearance sets
    /// to shown whenever the window's content changes its bar preferences.
    private var toolbarVisibilityObservation: NSKeyValueObservation?
    private var windowObservers: [NSObjectProtocol] = []
    /// Follows the window's title, which SwiftUI sets from the page shown.
    private var titleObservation: NSKeyValueObservation?
    /// Each button's place along the title bar at AppKit's own place, as its
    /// distance from the edge AppKit lays the title bar out from. In a
    /// right-to-left window that is the right edge, and the buttons keep their
    /// distance from it as the window's width changes.
    private var nativeButtonOrigins: [NSWindow.ButtonType: CGFloat] = [:]
    /// Each button's height at AppKit's own place, in its title bar's
    /// coordinates, and the height Crest last moved it to.
    private var nativeButtonHeights: [NSWindow.ButtonType: CGFloat] = [:]
    private var movedButtonHeights: [NSWindow.ButtonType: CGFloat] = [:]
    /// The sidebar's card, or nil where none stands in the window.
    private var anchor: BrowserWindowControlsAnchor?
    /// Whether the sidebar's card carries the controls. Otherwise they keep
    /// AppKit's place.
    private var carriesControls = false
    /// Whether the controls show at AppKit's place. On a card that carries
    /// them they show while the card is in the window, coming out and going
    /// away with it.
    private var isVisible = true
    /// Whether the window shows the system's standard title bar: while it is
    /// fullscreen and its title bar is revealed, and not once it starts to
    /// leave.
    private var showsStandardTitleBar = false {
        didSet {
            if showsStandardTitleBar != oldValue { titleBarCoverChanged(titleBarCover) }
        }
    }
    /// Follows the window that holds the title bar in fullscreen, which AppKit
    /// shows from just before the title bar slides down with the menu bar
    /// until just after it slides away.
    private var fullScreenTitleBarObservation: NSKeyValueObservation?

    /// Hears when the window starts to leave full screen, and when it has left
    /// with its toolbar showing again.
    var leavingFullScreenChanged: (Bool) -> Void = { _ in }
    /// Hears how much of the window's top the system's title bar and the menu
    /// bar cover in full screen, or 0 while they don't show there.
    var titleBarCoverChanged: (CGFloat) -> Void = { _ in }
    /// Whether the window is on its way out of full screen, as far as this
    /// view has heard. One that is back in full screen, or that the view no
    /// longer follows, isn't.
    private var isLeavingFullScreen = false {
        didSet {
            if isLeavingFullScreen != oldValue { leavingFullScreenChanged(isLeavingFullScreen) }
        }
    }

    /// How much of the window's top the revealed title bar covers in full
    /// screen, with the menu bar above it. Beside a camera housing, the menu
    /// bar has the room above the window.
    private var titleBarCover: CGFloat {
        guard showsStandardTitleBar, let window, let screen = window.screen,
            let titleBar = window.standardWindowButton(.closeButton)?.superview
        else { return 0 }
        let menuBar = NSApp.mainMenu?.menuBarHeight ?? 0
        return titleBar.frame.height + max(0, menuBar - (screen.frame.maxY - window.frame.maxY))
    }

    /// How far below AppKit's own place the close button stands now, partway
    /// through a move or wherever the last one left it.
    var windowControlsDrop: CGFloat {
        guard let window, let button = window.standardWindowButton(.closeButton), let parent = button.superview,
            let nativeY = nativeButtonHeights[.closeButton]
        else { return 0 }
        return parent.convert(NSPoint(x: 0, y: nativeY), to: nil).y - parent.convert(button.frame.origin, to: nil).y
    }

    // MARK: - Actions - Window

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window {
            restoreWindowChrome()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        showsStandardTitleBar = false
        captureOriginalChrome()
        observeWindow()
        if window?.styleMask.contains(.fullScreen) == true {
            observeFullScreenTitleBar()
        }
        applyBrowserChrome()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        positionWindowControls()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    // MARK: - Actions - Chrome

    func applyBrowserChrome() {
        guard let window else { return }
        // The window stays movable, so its title bar and the system's window
        // commands move it as they move any window. A page under the title bar
        // keeps its presses through `BrowserWindowTitleBarGuard`.
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
        applyTitleBar(to: window)
        applySystemToolbarMetrics(to: window)
        positionWindowControls()
        showWindowControls()
    }

    /// Shows the controls wherever they can be seen: at AppKit's place while
    /// the sidebar shows them, and on the card that carries them while any of
    /// them lies inside the window and the card is neither sliding nor
    /// tucked away. Fullscreen
    /// shows them with its title bar.
    private func showWindowControls() {
        guard let window else { return }
        let carrier = carriesControls ? anchor?.topEdge : nil
        let isAway = anchor.map { $0.isSliding || $0.isTucked } ?? false
        let onCard = carrier.map { !isAway && isInWindow(movedBy: cardOffset(of: $0, in: window).x) }
        let shows = window.styleMask.showsWindowControls(sidebarPresentationShowsControls: onCard ?? isVisible)
        for type in Self.buttonTypes {
            guard let button = window.standardWindowButton(type), button.isHidden == shows else { continue }
            button.isHidden = !shows
        }
    }

    /// Whether any of the controls lies inside the window once moved `offset`
    /// along from AppKit's place.
    private func isInWindow(movedBy offset: CGFloat) -> Bool {
        guard let window else { return false }
        let spans = Self.buttonTypes.compactMap { type -> ClosedRange<CGFloat>? in
            guard let origin = nativeButtonOrigins[type], let button = window.standardWindowButton(type) else {
                return nil
            }
            let nativeX = fromTitleBarLayoutEdge(origin, in: window)
            return (nativeX + offset)...(nativeX + offset + button.frame.width)
        }
        return spans.contains { $0.upperBound > 0 && $0.lowerBound < window.frame.width }
    }

    /// How far a card whose top edge is `topEdge` carries the controls from
    /// AppKit's place: along by as far as its end on the side AppKit puts
    /// them stands from the window's edge there, which is the right in a
    /// right-to-left window, and down by as far as its top stands below the
    /// window's.
    private func cardOffset(of topEdge: CGRect, in window: NSWindow) -> (x: CGFloat, drop: CGFloat) {
        let x =
            window.windowTitlebarLayoutDirection == .rightToLeft
            ? topEdge.maxX - window.frame.width
            : topEdge.minX
        // A card on its way in from above the window has its buttons above
        // their place by as much.
        let rise = anchor?.rise ?? 0
        return (x, Swift.max(0, window.frame.height - topEdge.maxY + rise) - rise)
    }

    /// `distance` on the pixels of `window`'s screen, rounded as SwiftUI
    /// rounds the cards' bars onto them, so the buttons and the bars' own
    /// controls share a line on a screen of any scale.
    private func onPixels(_ distance: CGFloat, of window: NSWindow) -> CGFloat {
        let scale = window.backingScaleFactor
        return (distance * scale).rounded() / scale
    }

    /// `x` along the window measured from the edge AppKit lays the title bar
    /// out from instead of its left, or the other way, which is the same sum.
    private func fromTitleBarLayoutEdge(_ x: CGFloat, in window: NSWindow) -> CGFloat {
        window.windowTitlebarLayoutDirection == .rightToLeft ? window.frame.width - x : x
    }

    /// Shows the title bar as Crest's chrome, transparent and without a title
    /// or separator, or while it is revealed in fullscreen as the system's
    /// standard one.
    private func applyTitleBar(to window: NSWindow) {
        let standard = showsStandardTitleBar
        let titleVisibility: NSWindow.TitleVisibility = standard ? .visible : .hidden
        if window.titleVisibility != titleVisibility {
            window.titleVisibility = titleVisibility
        }
        if window.titlebarAppearsTransparent == standard {
            window.titlebarAppearsTransparent = !standard
        }
        let separatorStyle: NSTitlebarSeparatorStyle = standard ? .automatic : .none
        if window.titlebarSeparatorStyle != separatorStyle {
            window.titlebarSeparatorStyle = separatorStyle
        }
    }

    /// Move the existing AppKit controls inside their titlebar, retaining their
    /// native actions, accessibility, sizes and order: as far along and down
    /// the card that carries them as AppKit's place lies in the window, or
    /// back at AppKit's own place. Fullscreen owns placement.
    private func positionWindowControls(atAppKitPlace: Bool = false) {
        guard let window, !window.styleMask.contains(.fullScreen) else { return }
        let card =
            atAppKitPlace || !carriesControls ? nil : anchor?.topEdge.map { cardOffset(of: $0, in: window) }
        // Buttons waiting out the card's slide stay where they are, hidden.
        let waits = card != nil && anchor?.isSliding == true
        for type in Self.buttonTypes {
            guard let button = window.standardWindowButton(type), let parent = button.superview else { continue }
            if nativeButtonOrigins[type] == nil {
                nativeButtonOrigins[type] = fromTitleBarLayoutEdge(
                    parent.convert(button.frame.origin, to: nil).x, in: window)
            }
            // AppKit puts a button back at its own height whenever it lays
            // the title bar out, so a height other than the one Crest left it
            // at is AppKit's.
            if movedButtonHeights[type].map({ abs(button.frame.minY - $0) > 0.01 }) ?? true {
                nativeButtonHeights[type] = button.frame.minY
            }
            guard let origin = nativeButtonOrigins[type], let nativeY = nativeButtonHeights[type] else { continue }
            let nativeX = fromTitleBarLayoutEdge(origin, in: window)
            let nativeWindowY = parent.convert(NSPoint(x: 0, y: nativeY), to: nil).y
            // Whole pixels along, so a card slowing to a stop moves them
            // only when it has moved a pixel.
            let along = nativeX + onPixels(card?.x ?? 0, of: window)
            let target = NSPoint(
                x: parent.convert(NSPoint(x: along, y: 0), from: nil).x,
                y: parent.convert(NSPoint(x: 0, y: nativeWindowY - (card?.drop ?? 0)), from: nil).y
            )
            // A button hidden past the window's edge stays where it is until
            // the card brings it back in: moving one lays the title bar out.
            let isOutside = along + button.frame.width <= 0 || along >= window.frame.width
            let staysAway = waits || (button.isHidden && isOutside)
            let moves =
                !staysAway && (abs(button.frame.minX - target.x) > 0.01 || abs(button.frame.minY - target.y) > 0.01)
            if moves {
                button.setFrameOrigin(target)
            }
            // The height the button rests at once any move ends: taking a
            // height it was never moved to for AppKit's would lower it by the
            // card's drop on every slow step of a slide.
            movedButtonHeights[type] = moves ? target.y : button.frame.minY
        }
    }

    /// Puts the controls on the sidebar card `anchor` marks while it
    /// carries them, or at AppKit's place otherwise, shown there as
    /// `isVisible` says.
    func configure(isVisible: Bool, anchor: BrowserWindowControlsAnchor?, carriesControls: Bool) {
        self.isVisible = isVisible
        self.carriesControls = carriesControls
        guard anchor !== self.anchor else { return }
        if self.anchor?.host === self { self.anchor?.host = nil }
        self.anchor = anchor
        anchor?.host = self
    }

    /// Keeps the controls on the card that carries them as it moves, in the
    /// same update that draws it there.
    func anchorMoved() {
        guard anchor != nil else { return }
        positionWindowControls()
        showWindowControls()
    }

    func restoreWindowChrome() {
        stopObservingWindow()
        guard let window, let originalChrome else { return }
        positionWindowControls(atAppKitPlace: true)
        nativeButtonOrigins.removeAll()
        nativeButtonHeights.removeAll()
        movedButtonHeights.removeAll()
        window.styleMask = window.styleMask.restoringBrowserChrome(to: originalChrome.styleMask)
        window.titleVisibility = originalChrome.titleVisibility
        window.titlebarAppearsTransparent = originalChrome.titlebarAppearsTransparent
        window.titlebarSeparatorStyle = originalChrome.titlebarSeparatorStyle
        window.toolbar = originalChrome.toolbar
        window.toolbarStyle = originalChrome.toolbarStyle
        window.contentView?.superview?.clipsToBounds =
            originalChrome.contentFrameClipsToBounds
        for (type, wasHidden) in originalChrome.buttonVisibility {
            window.standardWindowButton(type)?.isHidden = wasHidden
        }
        toolbarVisibilityObservation = nil
        chromeToolbar = nil
        self.originalChrome = nil
    }

    private func captureOriginalChrome() {
        guard let window, originalChrome == nil else { return }
        originalChrome = BrowserNativeWindowChromeSnapshot(
            styleMask: window.styleMask,
            titlebarAppearsTransparent: window.titlebarAppearsTransparent,
            titleVisibility: window.titleVisibility,
            titlebarSeparatorStyle: window.titlebarSeparatorStyle,
            toolbar: window.toolbar,
            toolbarStyle: window.toolbarStyle,
            contentFrameClipsToBounds:
                window.contentView?.superview?.clipsToBounds ?? false,
            buttonVisibility: Self.buttonTypes.map { type in
                (type, window.standardWindowButton(type)?.isHidden ?? false)
            }
        )
    }

    private func applySystemToolbarMetrics(to window: NSWindow) {
        // This runs on every update of the sidebar's animation. On macOS 26,
        // writing the frame view's property again, even unchanged, has it
        // redraw, which flickers a fullscreen window until the menu bar's
        // reveal redraws it.
        if let frameView = window.contentView?.superview, !frameView.clipsToBounds {
            frameView.clipsToBounds = true
        }
        let toolbar: BrowserChromeToolbar
        if let chromeToolbar {
            toolbar = chromeToolbar
        } else {
            toolbar = BrowserChromeToolbar(
                identifier: BrowserChromeToolbar.chromeIdentifier
            )
            toolbar.allowsUserCustomization = false
            toolbar.autosavesConfiguration = false
            toolbar.displayMode = .iconOnly
            toolbar.insertItem(withItemIdentifier: .flexibleSpace, at: 0)
            chromeToolbar = toolbar
            toolbarVisibilityObservation = toolbar.observe(\.isVisible) { [weak self] _, _ in
                // Settle after whoever changed it finishes its own update.
                DispatchQueue.main.async { [weak self] in
                    self?.applyBrowserChrome()
                }
            }
        }

        toolbar.chromeWindow = window
        toolbar.windowControlsHost = self
        if window.toolbar !== toolbar {
            window.toolbar = toolbar
        }
        if window.toolbarStyle != .unified {
            window.toolbarStyle = .unified
        }
        let shouldShowToolbar = window.styleMask.showsBrowserToolbar
        if toolbar.isVisible != shouldShowToolbar {
            toolbar.isVisible = shouldShowToolbar
        }
    }

    // MARK: - Actions - Observing

    private func observeWindow() {
        stopObservingWindow()
        guard let window else { return }
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.didUpdateNotification,
            NSWindow.didResizeNotification,
            NSWindow.willEnterFullScreenNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.willExitFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
        ]
        windowObservers = names.map { name in
            NotificationCenter.default.addObserver(
                forName: name,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.windowChanged(name)
                }
            }
        }
        observeWindowControls(of: window)
    }

    /// AppKit lays the controls out again at its own place whenever it lays
    /// out the title bar, which it does each time the window's title changes,
    /// with no window update or resize after it. A move made while it lays
    /// them out is ignored, so they go back once it is done: at once after a
    /// new title, which SwiftUI sets in the same pass that draws it, and on
    /// the next turn after anything else that moves them.
    private func observeWindowControls(of window: NSWindow) {
        titleObservation = window.observe(\.title) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.positionWindowControls()
            }
        }
        for type in Self.buttonTypes {
            guard let button = window.standardWindowButton(type) else { continue }
            windowObservers.append(
                NotificationCenter.default.addObserver(
                    forName: NSView.frameDidChangeNotification,
                    object: button,
                    queue: .main
                ) { [weak self] _ in
                    DispatchQueue.main.async { [weak self] in
                        self?.positionWindowControls()
                    }
                }
            )
        }
    }

    private func windowChanged(_ name: Notification.Name) {
        switch name {
        case NSWindow.didUpdateNotification:
            positionWindowControls()
            return
        case NSWindow.willEnterFullScreenNotification:
            positionWindowControls(atAppKitPlace: true)
            return
        case NSWindow.didEnterFullScreenNotification:
            isLeavingFullScreen = false
            observeFullScreenTitleBar()
        case NSWindow.willExitFullScreenNotification:
            // The title bar returns to the window as it leaves fullscreen, so
            // it is Crest's again before it does.
            stopObservingFullScreenTitleBar()
            showsStandardTitleBar = false
            if let window { applyTitleBar(to: window) }
            isLeavingFullScreen = true
            return
        case NSWindow.didExitFullScreenNotification:
            showsStandardTitleBar = false
        default:
            break
        }
        DispatchQueue.main.async { [weak self] in
            self?.applyBrowserChrome()
            if name == NSWindow.didExitFullScreenNotification { self?.isLeavingFullScreen = false }
        }
    }

    /// In fullscreen the title bar moves to a window of its own, which AppKit
    /// makes visible just before the title bar slides down with the menu bar
    /// and invisible again just after it slides away. The title bar changes
    /// with that window in the same update, so the change never shows.
    private func observeFullScreenTitleBar() {
        stopObservingFullScreenTitleBar()
        guard let window,
            let titleBarWindow = window.standardWindowButton(.closeButton)?.window,
            titleBarWindow !== window
        else { return }
        fullScreenTitleBarObservation = titleBarWindow.observe(
            \.alphaValue,
            options: [.initial]
        ) { [weak self] titleBarWindow, _ in
            MainActor.assumeIsolated {
                self?.fullScreenTitleBarChanged(isRevealed: titleBarWindow.alphaValue > 0)
            }
        }
    }

    private func fullScreenTitleBarChanged(isRevealed: Bool) {
        guard showsStandardTitleBar != isRevealed, let window else { return }
        showsStandardTitleBar = isRevealed
        applyTitleBar(to: window)
    }

    private func stopObservingFullScreenTitleBar() {
        fullScreenTitleBarObservation?.invalidate()
        fullScreenTitleBarObservation = nil
    }

    private func stopObservingWindow() {
        isLeavingFullScreen = false
        stopObservingFullScreenTitleBar()
        titleObservation?.invalidate()
        titleObservation = nil
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers.removeAll()
    }
}
