import AppKit
import SwiftUI

/// Routes sidebar selection keys and modifier clicks before row activation.
struct BrowserTabSelectionMonitor: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let assignment: BrowserSpaceRuntimeAssignment
    let activate: (UUID) -> Void
    var auxiliaryClick: ((UUID) -> Void)? = nil
    /// Whether the rows stand for their Space on a card of the Space manager,
    /// whichever Space the window shows.
    var actsAsShown = false
    var ownsFocus = false

    var body: some View {
        GeometryReader { proxy in
            Bridge(
                browser: browser, sidebarInteraction: sidebarInteraction, spaceAccess: spaceAccess,
                assignment: assignment, activate: activate, auxiliaryClick: auxiliaryClick, actsAsShown: actsAsShown,
                ownsFocus: ownsFocus, globalFrame: proxy.frame(in: .global))
        }
    }

    private struct Bridge: NSViewRepresentable {
        let browser: BrowserStore
        let sidebarInteraction: BrowserSidebarInteractionState
        let spaceAccess: BrowserSpaceAccessController
        let assignment: BrowserSpaceRuntimeAssignment
        let activate: (UUID) -> Void
        let auxiliaryClick: ((UUID) -> Void)?
        let actsAsShown: Bool
        let ownsFocus: Bool
        let globalFrame: CGRect

        func makeNSView(context: Context) -> SelectionView { SelectionView() }

        func updateNSView(_ view: SelectionView, context: Context) {
            view.browser = browser
            view.sidebarInteraction = sidebarInteraction
            view.spaceAccess = spaceAccess
            view.assignment = assignment
            view.activate = activate
            view.auxiliaryClick = auxiliaryClick
            view.actsAsShown = actsAsShown
            view.globalFrame = globalFrame
            if ownsFocus, view.isWithinReach, browser.selectedSpaceID == assignment.spaceID,
                view.window?.attachedSheet == nil,
                view.window?.firstResponder !== view
            {
                view.window?.makeFirstResponder(view)
            }
        }

        static func dismantleNSView(_ view: SelectionView, coordinator: ()) { view.stop() }
    }

    final class SelectionView: NSView {
        /// Every selection view, so the shell can offer the one in a window
        /// the keys pressed there.
        private static let views = NSHashTable<SelectionView>.weakObjects()

        weak var browser: BrowserStore?
        weak var sidebarInteraction: BrowserSidebarInteractionState?
        weak var spaceAccess: BrowserSpaceAccessController?
        var assignment: BrowserSpaceRuntimeAssignment?
        var activate: ((UUID) -> Void)?
        var auxiliaryClick: ((UUID) -> Void)?
        var actsAsShown = false
        var globalFrame: CGRect = .zero
        private var monitor: Any?
        private var windowObservers: [NSObjectProtocol] = []
        private var consumedDown = false
        private var closeSeries: BrowserSpaceRuntimeAssignment?
        private var repeatedClose: (tabID: UUID, point: CGPoint)?
        private var pressedAuxiliaryTabID: UUID?
        /// Whether the person can reach the rows: those on a card while the
        /// window shows the Space manager, and otherwise the window's own,
        /// which stay in place under the Space manager and would take what the
        /// person does to the card above them.
        var isWithinReach: Bool { browser?.showsSpaceManager == actsAsShown }
        override var acceptsFirstResponder: Bool { true }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func resignFirstResponder() -> Bool {
            browser?.tabMultiSelection.ownsKeyboardFocus = false
            return super.resignFirstResponder()
        }

        /// Offers a key press to the sidebar selection of the window it was
        /// pressed in, and answers whether the selection took it. The shell
        /// asks before any command claims the key: AppKit asks local monitors
        /// in an order that differs between the engines, so the selection's
        /// own monitor can come after the shell's.
        static func takesKey(_ event: NSEvent) -> Bool {
            guard event.type == .keyDown, let window = event.window else { return false }
            return views.allObjects.contains { $0.window === window && $0.handle(event) == nil }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else { return }
            Self.views.add(self)
            for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification] {
                windowObservers.append(
                    NotificationCenter.default.addObserver(
                        forName: name, object: window, queue: .main
                    ) { [weak self] _ in
                        MainActor.assumeIsolated { self?.sidebarInteraction?.cancel() }
                    })
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [
                .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .otherMouseDown, .otherMouseUp,
                .keyDown,
            ]) {
                [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            closeSeries = nil
            repeatedClose = nil
            windowObservers.forEach(NotificationCenter.default.removeObserver)
            windowObservers.removeAll()
        }

        func handle(_ event: NSEvent) -> NSEvent? {
            guard let eventWindow = window, event.window === eventWindow else { return event }
            if event.type == .leftMouseDown { repeatedClose = nil }
            if let press = repeatedClose {
                if event.type == .leftMouseDragged { return nil }
                if event.type == .leftMouseUp {
                    repeatedClose = nil
                    let point = point(of: event)
                    if let browser, let state = sidebarInteraction?.sidebarReorderState, let spaceAccess,
                        let assignment, assignment == closeSeries, isWithinReach,
                        browser.presentedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil,
                        state.containsSelectionControl(at: press.point, in: assignment),
                        state.containsSelectionControl(at: point, in: assignment),
                        state.auxiliaryClickTabID(at: point, in: assignment) == press.tabID
                    {
                        browser.closeTab(press.tabID, matching: assignment)
                    }
                    return nil
                }
            }
            if event.type == .leftMouseDragged || event.type == .leftMouseUp {
                sidebarInteraction?.sidebarReorderState.forwardPointerContinuation(
                    at: point(of: event), released: event.type == .leftMouseUp, eventTimestamp: event.timestamp)
                if event.type == .leftMouseDragged { return event }
            }
            guard let browser, let sidebarInteraction, let spaceAccess, let assignment, isWithinReach else {
                return event
            }
            if event.type == .otherMouseDown || event.type == .otherMouseUp {
                if browser.presentedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil {
                    handleAuxiliaryClick(event, interaction: sidebarInteraction, assignment: assignment)
                }
                return event
            }
            if event.type == .leftMouseDown {
                // AppKit directs a multi-click to the first view, even after
                // its tab closes. A replacement row can arrive a frame before
                // its button, so check the live control on release.
                let state = sidebarInteraction.sidebarReorderState
                let point = point(of: event)
                let repeats = event.clickCount > 1 && closeSeries == assignment
                closeSeries = nil
                if !event.modifierFlags.contains(.control) {
                    let overButton = state.containsSelectionControl(at: point, in: assignment)
                    if event.clickCount > 1, repeats || overButton,
                        let tabID = state.auxiliaryClickTabID(at: point, in: assignment)
                    {
                        closeSeries = assignment
                        repeatedClose = (tabID, point)
                        return nil
                    }
                    if overButton {
                        closeSeries = assignment
                        return event
                    }
                }
            }
            guard browser.selectedSpaceID == assignment.spaceID else { return event }
            guard
                browser.selectedUnlockedSpace(matching: assignment, accessController: spaceAccess) != nil
            else {
                browser.tabMultiSelection.clear()
                return event
            }
            let selection = browser.tabMultiSelection
            if event.type == .keyDown {
                if BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .escape,
                    sidebarInteraction.sidebarReorderState.hasLiftInFlight
                {
                    sidebarInteraction.sidebarReorderState.cancel()
                    selection.clear()
                    return nil
                }
                guard window?.firstResponder === self || selection.hasKeyboard(in: window) else { return event }
                return handleKey(event, browser: browser)
            }
            if event.type == .leftMouseUp {
                if consumedDown {
                    consumedDown = false
                    return nil
                }
                return event
            }
            guard let window,
                let id = sidebarInteraction.sidebarReorderState.selectionItem(
                    at: point(of: event), in: assignment)
            else {
                selection.clear()
                return event
            }
            let units = BrowserSidebarSelection.itemUnits(in: browser)
            selection.reconcile(units: units)
            if event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
                if !selection.contains(id) { selection.clear() }
                return event
            }
            let command = event.modifierFlags.contains(.command)
            let shift = event.modifierFlags.contains(.shift)
            if command || shift {
                selection.click(
                    id, units: units, command: command, shift: shift,
                    activeItem: browser.selectedTabID(in: assignment.spaceID).map(BrowserSelectionItemID.tab))
                window.makeFirstResponder(self)
                consumedDown = true
                return nil
            }
            // Preserve a selected set on mouse-down so dragging it carries the
            // set. The activation button collapses it only after a plain click.
            if !selection.contains(id) { selection.click(id, units: units) }
            return event
        }

        private func point(of event: NSEvent) -> CGPoint {
            let local = convert(event.locationInWindow, from: nil)
            return CGPoint(x: globalFrame.minX + local.x, y: globalFrame.minY + local.y)
        }

        /// A middle click closes or unloads the tab it went down and came up
        /// on, in whichever Space the rows belong to.
        private func handleAuxiliaryClick(
            _ event: NSEvent, interaction: BrowserSidebarInteractionState, assignment: BrowserSpaceRuntimeAssignment
        ) {
            guard event.buttonNumber == 2 else { return }
            let hitTabID = interaction.sidebarReorderState.auxiliaryClickTabID(at: point(of: event), in: assignment)
            if event.type == .otherMouseDown {
                pressedAuxiliaryTabID = hitTabID
            } else if let pressedID = pressedAuxiliaryTabID {
                pressedAuxiliaryTabID = nil
                if let hitTabID, hitTabID == pressedID { auxiliaryClick?(hitTabID) }
            }
        }

        private func handleKey(_ event: NSEvent, browser: BrowserStore) -> NSEvent? {
            guard let sidebarInteraction else { return event }
            let selection = browser.tabMultiSelection
            let units = BrowserSidebarSelection.itemUnits(in: browser)
            selection.reconcile(units: units)
            let command = event.modifierFlags.contains(.command)
            let shift = event.modifierFlags.contains(.shift)
            if BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .escape {
                sidebarInteraction.sidebarReorderState.cancel()
                selection.clear()
                return nil
            }
            let key = BrowserShortcutKey(event: event)
            if command, key == .character("a") {
                if shift { selection.clear() } else { selection.selectAll(units: units) }
                return nil
            }
            // Command-W goes on to Close Tab, which closes the selection while
            // it has the keyboard; see `BrowserCommandActions.closeTabOrWindow`.
            if command, !shift, !event.modifierFlags.contains(.option),
                !event.modifierFlags.contains(.control), let id = selection.focusedItem,
                let request = BrowserSidebarSelection.capture(for: id, in: browser), let spaceAccess
            {
                let actions = BrowserTabBatchActions(browser: browser, spaceAccess: spaceAccess)
                switch key {
                case .character("c"):
                    actions.copyLinks(request)
                    return nil
                case .character("d"):
                    actions.perform(browser.duplicating(request), for: request)
                    return nil
                default: break
                }
                if BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .delete {
                    actions.perform(browser.deleting(request), for: request)
                    return nil
                }
            }
            if let key = BrowserShortcutHardwareKeyCode(rawValue: event.keyCode),
                [.leftArrow, .rightArrow, .downArrow, .upArrow, .home, .end].contains(key), !units.isEmpty
            {
                let current =
                    units.firstIndex { $0.contains(selection.focusedItem ?? selection.anchorItem ?? units[0][0]) } ?? 0
                let backwards = key == .leftArrow || key == .upArrow || key == .home
                let edge = command || key == .home || key == .end
                let index =
                    edge
                    ? (backwards ? 0 : units.count - 1) : min(max(current + (backwards ? -1 : 1), 0), units.count - 1)
                selection.click(
                    units[index][0], units: units, command: command && !edge, shift: shift,
                    activeItem: assignment.flatMap { browser.selectedTabID(in: $0.spaceID) }.map(
                        BrowserSelectionItemID.tab))
                if !shift { selection.selectForKeyboard(units[index][0], units: units) }
                return nil
            }
            if BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .returnKey, let id = selection.focusedItem {
                if let tabID = id.tabID { activate?(tabID) }
                if let folderID = id.folderID,
                    let folder = browser.shownSpace?.folders.model(folderID)
                {
                    browser.setFolderCollapsed(
                        folderID, in: browser.selectedSpaceID, isCollapsed: !folder.isCollapsed)
                }
                return nil
            }
            return event
        }

        override func selectAll(_ sender: Any?) {
            guard let browser, sidebarInteraction != nil else { return }
            browser.tabMultiSelection.selectAll(
                units: BrowserSidebarSelection.itemUnits(in: browser))
        }
    }
}

extension BrowserTabMultiSelection {
    // MARK: - Actions - Keyboard

    /// Whether the keys pressed in `window` act on the selection: it is
    /// engaged, and neither a page, a text field nor a shortcut recorder there
    /// has the keyboard. Any other view holding the keyboard, such as one a
    /// card, a button or a menu in the sidebar left it on, leaves the keys to
    /// the selection.
    func hasKeyboard(in window: NSWindow?) -> Bool {
        guard isEngaged, let window else { return false }
        let responder = window.firstResponder
        return !(responder is NSText) && !(responder is ShortcutRecorderButton)
            && !BrowserWebHostView.isPageContent(responder)
    }
}
