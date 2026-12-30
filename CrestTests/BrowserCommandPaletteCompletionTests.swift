import Foundation
import XCTest

@testable import Crest

@MainActor
final class BrowserCommandPaletteCompletionTests: XCTestCase {
    func testLiveLockSelectionSpaceAndProfileChangesHideAndRejectCompletion() async {
        let tab = TabState.Seed(title: "Example", url: URL(string: "https://example.com/path"), placement: .current)
        let original = makeSpace([tab])
        let other = makeSpace([
            TabState.Seed(title: "Private", url: URL(string: "https://secret.example/path"), placement: .current)
        ])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [original, other]),
            showing: original.id, tabs: [original.id: tab.id])
        let access = BrowserSpaceAccessController()
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(original.id), selectedTabID: tab.id, initialQuery: "",
            commands: nil,
            isSourceAvailable: {
                browser.isPaletteSourceAvailable($0, accessController: access)
            },
            dismiss: {})
        model.applyCompletion = { _, _ in XCTFail("Stale proposal was accepted") }
        model.updateCompletionEditing(text: "example.c", selection: NSRange(location: 9, length: 0), isComposing: false)
        await model.waitForPendingResults()
        XCTAssertNotNil(model.urlCompletion)
        browser.selectPresentedSpace(other.id)
        XCTAssertNil(model.urlCompletion)
        XCTAssertFalse(model.acceptURLCompletion())
        browser.removeSpaceForTesting(other.id)
        browser.updateSpaceAccessPolicy(.deviceOwnerAuthentication, in: original.id)
        XCTAssertNil(model.urlCompletion)
        XCTAssertFalse(model.acceptURLCompletion())
        browser.unlockForTesting(original)
        browser.updateSpaceAccessPolicy(.open, in: original.id)
        browser.dismissShownTab(tab.id, in: original.id)
        XCTAssertNil(model.urlCompletion)
        browser.replaceProfileForTesting(of: original.id)
        browser.activateSessionTab(tab.id, in: original.id)
        XCTAssertNil(model.urlCompletion)
        XCTAssertFalse(model.acceptURLCompletion())
    }

    func testTabAfterABurstOfEditsAcceptsTheLastEditsCompletion() async {
        let tabs = ["alpha", "bravo", "delta"].map {
            TabState.Seed(title: $0, url: URL(string: "https://\($0).example/"), placement: .current)
        }
        let space = makeSpace(tabs)
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tabs[0].id])
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(space.id), selectedTabID: tabs[0].id, initialQuery: "",
            commands: nil, isSourceAvailable: { _ in true }, dismiss: {})
        var accepted: [String] = []
        model.applyCompletion = { text, _ in accepted.append(text) }

        for text in ["alp", "bra", "del"] {
            model.updateCompletionEditing(
                text: text, selection: NSRange(location: text.utf16.count, length: 0), isComposing: false)
        }
        model.pressTab()
        await model.waitForPendingResults()

        XCTAssertEqual(accepted, ["ta.example"])
    }

    func testOversizedClipboardDoesNotPreventPaletteFromOpening() {
        let tab = TabState.Seed(title: "Example", url: URL(string: "https://example.com/path"), placement: .current)
        let space = makeSpace([tab])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tab.id])
        let preferenceStore = BrowserAppPreferenceStore.shared
        let previousPalette = preferenceStore.palette
        defer { preferenceStore.palette = previousPalette }
        let palette = PalettePreferences.default.offering(.pasteAndGo, true)
        preferenceStore.palette = palette
        var preferences = AppPreferences.default
        preferences.palette = palette
        XCTAssertTrue(
            browser.sendAppPreferences(
                SetAppPreferences(workspaceID: browser.family.workspaceID, preferences: preferences)))

        func openPalette(clipboard: String) -> BrowserCommandPaletteModel {
            BrowserCommandPaletteModel(
                browser: browser, space: browser.spaceModel(space.id), selectedTabID: tab.id, initialQuery: "",
                commands: nil, isSourceAvailable: { _ in true }, dismiss: {}, readPasteboard: { clipboard })
        }

        let copiedAddress = "https://clipboard.example/"
        XCTAssertTrue(
            openPalette(clipboard: copiedAddress).items.contains {
                $0.row.kind == .pasteAndGo && $0.row.address == copiedAddress
            })

        // The input alone exceeds the native query's 16 MiB limit.
        let oversizedText = String(repeating: "x", count: 16 * 1024 * 1024 + 1)
        let paletteWithoutPaste = openPalette(clipboard: oversizedText)
        XCTAssertFalse(paletteWithoutPaste.items.contains { $0.row.kind == .pasteAndGo })
        XCTAssertEqual(paletteWithoutPaste.items, openPalette(clipboard: "").items)
    }

    func testEscapeRestoresAnEditedAddressOnlyOnce() async {
        let address = "https://example.com/path"
        let tab = TabState.Seed(title: "Example", url: URL(string: address), placement: .current)
        let space = makeSpace([tab])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tab.id])
        var dismissed = false
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(space.id), selectedTabID: tab.id, initialQuery: address,
            commands: nil, isSourceAvailable: { _ in true }, dismiss: { dismissed = true })
        let edit = BrowserAddressEdit()
        edit.begin(model, reduceMotion: true)
        var replacements: [String] = []
        model.replaceText = { replacements.append($0) }
        model.updateCompletionEditing(text: "draft", selection: NSRange(location: 5, length: 0), isComposing: false)
        XCTAssertTrue(model.requestedResults)
        await model.waitForPendingResults()
        XCTAssertNotNil(edit.selectedResult)
        XCTAssertEqual(edit.selectedResult, model.items.first)
        edit.escape(model)
        XCTAssertNil(edit.selectedResult)
        XCTAssertEqual(model.query, address)
        XCTAssertFalse(model.requestedResults)
        XCTAssertFalse(dismissed)
        edit.escape(model)
        XCTAssertTrue(dismissed)
        XCTAssertEqual(replacements, [address])
    }

    func testAnOpenAddressFollowsItsPageUntilThePersonEditsIt() async {
        let first = "https://example.com/first"
        let second = "https://example.com/second"
        let third = "https://example.com/third"
        let tab = TabState.Seed(title: "Example", url: URL(string: first), placement: .current)
        let space = makeSpace([tab])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tab.id])
        var isAvailable = true
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(space.id), selectedTabID: tab.id, initialQuery: first,
            commands: nil, isSourceAvailable: { _ in isAvailable }, dismiss: {})
        var replacements: [String] = []
        var selections = 0
        model.replaceText = { replacements.append($0) }
        model.selectAddress = { selections += 1 }
        var selectsAll = true
        model.selectsAddress = { selectsAll }

        model.followAddress(second)
        XCTAssertEqual(model.query, second)
        XCTAssertEqual(replacements, [second])
        XCTAssertEqual(selections, 1)
        XCTAssertFalse(model.requestedResults)
        model.followAddress("")
        XCTAssertEqual(model.query, second)

        // A caret placed in the address stays, and so does an open list.
        selectsAll = false
        model.followAddress(first)
        XCTAssertEqual(model.query, second)
        model.followAddress(second)
        selectsAll = true
        model.revealResults()
        model.followAddress(first)
        XCTAssertEqual(model.query, second)
        model.followAddress(second)
        XCTAssertEqual(replacements, [second])

        // A draft stays, and putting the address back gives the page's own.
        model.updateCompletionEditing(text: "draft", selection: NSRange(location: 5, length: 0), isComposing: false)
        await model.waitForPendingResults()
        model.followAddress(third)
        XCTAssertEqual(model.query, "draft")
        XCTAssertTrue(model.restoreOpeningAddress())
        XCTAssertEqual(model.query, third)

        // Another tab's address is never this page's.
        isAvailable = false
        model.followAddress(first)
        XCTAssertEqual(model.openedWith, third)
        XCTAssertEqual(replacements, [second, third])
    }

    func testReturnInAnEmptyTopFieldCannotOpenAnUnseenClipboardAddress() async {
        let tab = TabState.Seed(title: "Example", url: URL(string: "https://example.com/"), placement: .current)
        let space = makeSpace([tab])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tab.id])
        let store = BrowserAppPreferenceStore.shared
        let previous = store.palette
        defer { store.palette = previous }
        var preferences = AppPreferences.default
        preferences.palette = preferences.palette.offering(.pasteAndGo, true)
        store.palette = preferences.palette
        XCTAssertTrue(
            browser.sendAppPreferences(
                SetAppPreferences(workspaceID: browser.family.workspaceID, preferences: preferences)))
        var committed = false
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(space.id), selectedTabID: tab.id, initialQuery: "",
            commands: nil, didCommit: { committed = true }, isSourceAvailable: { _ in true }, dismiss: {},
            readPasteboard: { "https://clipboard.example/" })
        await model.waitForPendingResults()
        guard let offer = model.items.first(where: { $0.row.kind == .pasteAndGo }) else {
            return XCTFail("Expected a clipboard offer")
        }
        model.moveSelection(by: offer.index - model.selectedResultIndex)
        model.pressReturn(locationOnly: true)
        await model.waitForPendingResults()
        XCTAssertFalse(committed)
        XCTAssertEqual(browser.shownTab?.url, "https://example.com/")
    }

    private func makeSpace(_ tabs: [TabState.Seed]) -> SpaceState.Seed {
        SpaceState.Seed(
            name: "Current", symbol: "globe", accent: .indigo, folders: [],
            tabs: tabs)
    }

}
