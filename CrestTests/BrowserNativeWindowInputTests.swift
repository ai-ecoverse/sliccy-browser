import AppKit
import SwiftUI
import XCTest

@testable import Crest

@MainActor
final class BrowserNativeWindowInputTests: XCTestCase {
    func testAPageHoldsTheWindowStillOnlyWhileThePointerIsOnItsTop() throws {
        let window = makeWindow()
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        content.addSubview(BrowserNativeWindowControlsHostView())
        let page = NSView(frame: NSRect(x: 260, y: 0, width: 640, height: 600))
        content.addSubview(page)
        window.layoutIfNeeded()
        let tracker = BrowserTitleBarPointerTracker(view: page, region: .page)
        let titleBarBottom = window.contentLayoutRect.maxY
        XCTAssertLessThan(titleBarBottom, content.bounds.maxY)

        // On the page under the title bar, or on its way up to it, the window
        // server gets no strip to drag the window from.
        tracker.mouseMoved(with: try pointer(at: NSPoint(x: 500, y: titleBarBottom + 10), in: window))
        XCTAssertFalse(window.isMovable)
        tracker.mouseMoved(with: try pointer(at: NSPoint(x: 500, y: 200), in: window))
        XCTAssertTrue(window.isMovable)
        tracker.mouseMoved(with: try pointer(at: NSPoint(x: 500, y: titleBarBottom - 10), in: window))
        XCTAssertFalse(window.isMovable)

        // Anywhere else the window moves as any window does.
        tracker.mouseExited(with: try pointer(at: NSPoint(x: 100, y: titleBarBottom + 10), in: window))
        XCTAssertTrue(window.isMovable)
        tracker.mouseMoved(with: try pointer(at: NSPoint(x: 100, y: titleBarBottom + 10), in: window))
        XCTAssertTrue(window.isMovable)
    }

    func testAControlUnderTheTitleBarHoldsTheWindowStillOnlyWhileThePointerIsOnIt() throws {
        let window = makeWindow()
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        content.addSubview(BrowserNativeWindowControlsHostView())
        window.layoutIfNeeded()
        let top = content.bounds.maxY
        let field = NSView(frame: NSRect(x: 100, y: top - 46, width: 400, height: 36))
        let lowerField = NSView(frame: NSRect(x: 100, y: 200, width: 400, height: 36))
        content.addSubview(field)
        content.addSubview(lowerField)
        let tracker = BrowserTitleBarPointerTracker(view: field, region: .control)
        let lowerTracker = BrowserTitleBarPointerTracker(view: lowerField, region: .control)
        XCTAssertLessThan(window.contentLayoutRect.maxY, top - 10)

        // A press on the field under the title bar reaches the field, so a
        // drag across its text selects it rather than moving the window.
        tracker.mouseEntered(with: try pointer(at: NSPoint(x: 300, y: top - 28), in: window))
        XCTAssertFalse(window.isMovable)

        // Off the field, or on a control below the title bar, the window
        // moves as any window does.
        tracker.mouseExited(with: try pointer(at: NSPoint(x: 700, y: top - 28), in: window))
        XCTAssertTrue(window.isMovable)
        lowerTracker.mouseEntered(with: try pointer(at: NSPoint(x: 300, y: 218), in: window))
        XCTAssertTrue(window.isMovable)
    }

    func testGuardedButtonLeavesDisabledButtonsAndTheGapDraggable() throws {
        let window = makeWindow()
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        let hosting = NSHostingView(
            rootView: HStack {
                Button("Enabled") {}
                Spacer()
                Button("Disabled") {}
                    .disabled(true)
            }
            .buttonStyle(CrestChromeButtonStyle())
            .environment(\.guardsTitleBarInput, true)
            .padding(.horizontal, 100)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
        )
        hosting.sizingOptions = []
        hosting.frame = content.bounds
        hosting.autoresizingMask = [.width, .height]
        content.addSubview(hosting)
        content.addSubview(BrowserNativeWindowControlsHostView())
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        let areas = controlAreas(in: hosting)
        XCTAssertEqual(areas.count, 1)
        let area = try XCTUnwrap(areas.first)
        let tracker = try XCTUnwrap(area.trackingAreas.compactMap { $0.owner as? BrowserTitleBarPointerTracker }.first)
        let hitTarget = area.convert(area.bounds, to: nil)
        XCTAssertGreaterThan(hitTarget.maxY, window.contentLayoutRect.maxY)

        tracker.mouseMoved(with: try pointer(at: NSPoint(x: hitTarget.midX, y: hitTarget.midY), in: window))
        XCTAssertFalse(window.isMovable)
        tracker.mouseMoved(with: try pointer(at: NSPoint(x: hosting.bounds.midX, y: hitTarget.midY), in: window))
        XCTAssertTrue(window.isMovable)
    }

    func testAnOpenCommandPaletteKeepsTheKeyboardUntilItLeaves() async throws {
        let window = BrowserMacWindowKind.browser.makeWindow(identifiedBy: UUID())
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        let host = BrowserWebHostView(frame: content.bounds)
        content.addSubview(host)
        let page = NSView(frame: host.bounds)
        let input = NSTextField(string: "")
        page.addSubview(input)
        host.attach(page)
        XCTAssertTrue(window.makeFirstResponder(input))

        let browser = BrowserStore.hostingPages(.preview)
        let palette = BrowserCommandPalette(
            browser: browser, space: browser.shownSpace, selectedTabID: browser.shownTab?.id,
            initialQuery: "address", isSourceAvailable: { _ in true }, dismiss: {})
        let stage = BrowserCommandPaletteStageView<BrowserCommandPalette>()
        stage.frame = content.bounds
        content.addSubview(stage)
        stage.show(palette, scrim: nil, fromBelow: false, along: nil)
        stage.layoutSubtreeIfNeeded()
        try await waitUntil("the palette to take focus") {
            (window.firstResponder as? NSTextView)?.isDescendant(of: stage) == true
        }
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.insertText("early", replacementRange: editor.selectedRange())
        XCTAssertFalse(window.makeFirstResponder(input))
        XCTAssertTrue(window.firstResponder === editor)
        editor.insertText("tail", replacementRange: editor.selectedRange())
        XCTAssertEqual(editor.string, "earlytail")
        XCTAssertNil(input.currentEditor())

        // The page cannot claim a vacant keyboard either. A native control can.
        XCTAssertTrue(window.makeFirstResponder(nil))
        XCTAssertFalse(window.makeFirstResponder(input))
        let control = NSTextField(string: "")
        content.addSubview(control)
        XCTAssertTrue(window.makeFirstResponder(control))
        XCTAssertNotNil(control.currentEditor())

        stage.show(nil, scrim: nil, fromBelow: false, along: nil)
        XCTAssertTrue(window.firstResponder === control.currentEditor())
        XCTAssertTrue(window.makeFirstResponder(input))

        // The editor in the top bar has no overlay card to protect its focus.
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.shownSpace, selectedTabID: browser.shownTab?.id,
            initialQuery: "address", commands: nil, isSourceAvailable: { _ in true }, dismiss: {})
        let field = NSHostingView(
            rootView: BrowserPlatformCommandPaletteField(
                model: model, presentation: .droppingFromBar, identifier: "address", focused: true
            ).environment(\.browserAddressEdit, BrowserAddressEdit()))
        field.frame = content.bounds
        content.addSubview(field)
        field.layoutSubtreeIfNeeded()
        try await waitUntil("the top field to take focus") {
            (window.firstResponder as? NSTextView)?.isDescendant(of: field) == true
        }
        XCTAssertFalse(window.makeFirstResponder(input))
        field.removeFromSuperview()
        XCTAssertTrue(window.makeFirstResponder(input))
        XCTAssertTrue(window.firstResponder === input.currentEditor())

        stage.show(palette, scrim: nil, fromBelow: false, along: nil)
        stage.removeFromSuperview()
        XCTAssertTrue(window.makeFirstResponder(input))
    }

    func testAddressResultsLeaveMouseSelectionToTheField() async throws {
        let window = BrowserMacWindowKind.browser.makeWindow(identifiedBy: UUID())
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        let browser = BrowserStore.hostingPages(.preview)
        let edit = BrowserAddressEdit()
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.shownSpace, selectedTabID: browser.shownTab?.id,
            initialQuery: "https://example.com/path", commands: nil, isSourceAvailable: { _ in true }, dismiss: {})
        let field = CGRect(x: content.bounds.midX - 180, y: content.bounds.midY - 18, width: 360, height: 36)
        let host = NSHostingView(
            rootView: BrowserPlatformCommandPaletteField(
                model: model, presentation: .droppingFromBar, identifier: "address", focused: true
            )
            .frame(width: field.width, height: field.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { BrowserAddressResults(edit: edit, model: model, field: field) }
            .environment(\.browserAddressEdit, edit))
        host.frame = content.bounds
        content.addSubview(host)
        host.layoutSubtreeIfNeeded()
        try await waitUntil("the address to take focus") { window.firstResponder is NSTextView }
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        let center = editor.convert(CGPoint(x: editor.visibleRect.midX, y: editor.visibleRect.midY), to: content)
        XCTAssertTrue(host.hitTest(center) === editor)
        let outside = CGPoint(x: center.x, y: center.y - 100)
        XCTAssertTrue(host.hitTest(outside) is BrowserPlatformCommandPaletteDismissLayer.ClickView)
    }

    func testAnOpenAddressFollowsItsPageWithoutListingSuggestions() async throws {
        let window = BrowserMacWindowKind.browser.makeWindow(identifiedBy: UUID())
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        let browser = BrowserStore.hostingPages(.preview)
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.shownSpace, selectedTabID: browser.shownTab?.id,
            initialQuery: "https://example.com/first", commands: nil, isSourceAvailable: { _ in true }, dismiss: {})
        let host = NSHostingView(
            rootView: BrowserPlatformCommandPaletteField(
                model: model, presentation: .droppingFromBar, identifier: "address", focused: true
            ).environment(\.browserAddressEdit, BrowserAddressEdit()))
        host.frame = content.bounds
        content.addSubview(host)
        host.layoutSubtreeIfNeeded()
        try await waitUntil("the address to take focus") { window.firstResponder is NSTextView }
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)

        let address = "https://example.com/second"
        model.followAddress(address)
        await model.waitForPendingResults()
        XCTAssertEqual(editor.string, address)
        XCTAssertEqual(model.query, address)
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: address.utf16.count))
        XCTAssertFalse(model.requestedResults)

        // A caret placed in the address stays, with the text it is in, and
        // Escape then has the page's own address to go back to.
        let caret = NSRange(location: 8, length: 0)
        editor.setSelectedRange(caret)
        let third = "https://example.com/third"
        model.followAddress(third)
        XCTAssertEqual(editor.string, address)
        XCTAssertEqual(editor.selectedRange(), caret)
        XCTAssertTrue(model.restoreOpeningAddress())
        XCTAssertEqual(editor.string, third)
    }

    func testBackgroundSelectionClearsOnlyItsOwnEditor() throws {
        let front = makeWindow()
        let background = makeWindow()
        defer {
            background.close()
            front.close()
        }
        let typing = NSTextField(string: "")
        let editing = NSTextField(string: "")
        front.contentView?.addSubview(typing)
        background.contentView?.addSubview(editing)
        front.makeKeyAndOrderFront(nil)
        XCTAssertTrue(front.makeFirstResponder(typing))
        let editor = try XCTUnwrap(typing.currentEditor())
        editor.insertText("first")

        let next = TabState.Seed.startPage()
        let first = SpaceState.Seed(name: "One", symbol: "circle", accent: .indigo, tabs: [.startPage(), next])
        let second = SpaceState.Seed(name: "Two", symbol: "circle", accent: .indigo, tabs: [.startPage()])
        let browser = BrowserStore.hostingPages(SessionState.Seed(spaces: [first, second]))
        let model = BrowserRootModel(
            browser: browser, pages: BrowserPagePool(browser: browser), chrome: BrowserChromeState(),
            spaceAccess: BrowserSpaceAccessController(), windowState: nil, startupBehavior: .lastActiveTab,
            persistedSidebarWidth: BrowserChromeLayout.sidebarIdealWidth)
        model.pages.bindNativeWindow(background)
        model.isPrepared = true
        XCTAssertTrue(background.makeFirstResponder(editing))
        XCTAssertNotNil(editing.currentEditor())
        browser.selectTab(next.id)
        XCTAssertEqual(browser.shownTab?.id, next.id)
        model.synchronizeAfterSelectionChange()
        XCTAssertNil(editing.currentEditor())
        XCTAssertTrue(front.firstResponder === editor)

        XCTAssertTrue(background.makeFirstResponder(editing))
        XCTAssertNotNil(editing.currentEditor())
        browser.selectSpace(second.id)
        XCTAssertEqual(browser.selectedSpaceID, second.id)
        model.synchronizeAfterSpaceChange()
        XCTAssertNil(editing.currentEditor())
        XCTAssertTrue(front.firstResponder === editor)
        editor.insertText("last")
        XCTAssertEqual(editor.string, "firstlast")

        // The field of the Start Page a window arrives at keeps the keys.
        let arrived = BrowserPlatformCommandPaletteField.Field(string: "")
        arrived.wantsKeyboard = true
        background.contentView?.addSubview(arrived)
        XCTAssertNotNil(arrived.currentEditor())
        browser.selectSpace(first.id)
        model.synchronizeAfterSpaceChange()
        XCTAssertNotNil(arrived.currentEditor())
    }

    func testAReplayedLocationShortcutReachesTheMenuBeforeTypeahead() throws {
        let window = makeWindow()
        defer { window.close() }
        let shortcut = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 1,
                windowNumber: window.windowNumber, context: nil, characters: "l", charactersIgnoringModifiers: "l",
                isARepeat: false, keyCode: 37))
        let letter = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 2,
                windowNumber: window.windowNumber, context: nil, characters: "l", charactersIgnoringModifiers: "l",
                isARepeat: false, keyCode: 37))
        XCTAssertTrue(shortcut.window === window)
        let page = BrowserMacPageKeptShortcut()
        page.pageSees(shortcut, of: .openLocation, shortcut: BrowserShortcut(key: .character("l"), modifiers: .command))
        NSApp.sendEvent(letter)
        NSApp.sendEvent(shortcut)
        _ = page.pageLetGo(shortcut)
        BrowserCommandPaletteTypeahead.hold(in: window)
        BrowserCommandPaletteTypeahead.handOver(in: window)
        let replay = NSApp.nextEvent(matching: .keyDown, until: .distantPast, inMode: .default, dequeue: true)
        XCTAssertEqual(replay, letter)
        let next = NSApp.nextEvent(matching: .keyDown, until: .distantPast, inMode: .default, dequeue: false)
        XCTAssertNotEqual(next, shortcut)
        XCTAssertNotEqual(next, letter)
    }

    func testOpeningAddressReplaysTypingBeforeEscape() throws {
        let window = makeWindow()
        defer { window.close() }
        let letter = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1,
                windowNumber: window.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a",
                isARepeat: false, keyCode: 0))
        let escape = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 2,
                windowNumber: window.windowNumber, context: nil, characters: "\u{1b}",
                charactersIgnoringModifiers: "\u{1b}",
                isARepeat: false, keyCode: BrowserShortcutHardwareKeyCode.escape.rawValue))
        BrowserCommandPaletteTypeahead.hold(in: window)
        NSApp.sendEvent(letter)
        NSApp.sendEvent(escape)
        BrowserCommandPaletteTypeahead.handOver(in: window)
        let replay = NSApp.nextEvent(matching: .keyDown, until: .distantPast, inMode: .default, dequeue: true)
        XCTAssertEqual(replay, letter)
        let next = NSApp.nextEvent(matching: .keyDown, until: .distantPast, inMode: .default, dequeue: true)
        XCTAssertEqual(next, escape)
    }

    private func controlAreas(in view: NSView) -> [BrowserWindowTitleBarControlAreaView] {
        if let area = view as? BrowserWindowTitleBarControlAreaView { return [area] }
        return view.subviews.flatMap(controlAreas(in:))
    }

    private func pointer(at location: NSPoint, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.mouseEvent(
                with: .mouseMoved, location: location, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0
            ))
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        return window
    }
}
