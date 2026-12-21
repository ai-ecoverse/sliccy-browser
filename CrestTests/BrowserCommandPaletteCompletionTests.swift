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
        browser.clearPresentedTabSelection(in: original.id)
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

    private func makeSpace(_ tabs: [TabState.Seed]) -> SpaceState.Seed {
        SpaceState.Seed(
            name: "Current", symbol: "globe", accent: .indigo, folders: [],
            tabs: tabs)
    }

}
