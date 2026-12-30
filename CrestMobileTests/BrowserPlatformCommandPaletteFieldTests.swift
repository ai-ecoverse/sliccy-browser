import XCTest

@testable import CrestMobile

@MainActor
final class BrowserPlatformCommandPaletteFieldTests: XCTestCase {
    private typealias Field = BrowserPlatformCommandPaletteField

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    func testReplacingTheTextLeavesTheCursorAtItsEnd() throws {
        let (field, _, coordinator) = try makeField()
        field.insertText("@tabs dunnart")

        for text in ["dunnart", "", "Füße 🦘"] {
            coordinator.replaceText(text)

            XCTAssertEqual(field.text, text)
            let selection = try XCTUnwrap(field.selectedTextRange)
            XCTAssertEqual(field.compare(selection.start, to: field.endOfDocument), .orderedSame)
            XCTAssertEqual(field.compare(selection.end, to: field.endOfDocument), .orderedSame)
        }
    }

    /// A hardware keyboard's keys can reach the field while its text is being
    /// replaced, before the palette hears of them.
    func testReplacingTheTextCarriesOverWhatThePaletteHasNotHeard() async throws {
        for (typed, unheard, expected) in [("dunn", "dunnart", "quokkaart"), ("dunnart", "dunn", "quo")] {
            let (field, model, coordinator) = try makeField()
            field.insertText(typed)
            field.delegate = nil
            field.removeTarget(coordinator, action: nil, for: .editingChanged)
            field.text = unheard
            XCTAssertEqual(model.query, typed)

            coordinator.replaceText("quokka")

            XCTAssertEqual(field.text, expected)
            XCTAssertEqual(model.query, expected)
            let selection = try XCTUnwrap(field.selectedTextRange)
            XCTAssertEqual(field.compare(selection.start, to: field.endOfDocument), .orderedSame)
        }
    }

    func testTypingAScopeAndASearchKeepsTheSearchInTheField() async throws {
        let (field, model, coordinator) = try makeField()
        for letter in "@tabs dunnart" { field.insertText(String(letter)) }
        await model.waitForPendingResults()
        withExtendedLifetime(coordinator) {}

        XCTAssertNotNil(model.activeScope)
        XCTAssertEqual(field.text, "dunnart")
        XCTAssertEqual(model.query, "dunnart")
    }

    func testDeleteInAnEmptyFieldLeavesTheScopeOnlyOnceTheTextIsGone() async throws {
        let (field, model, coordinator) = try makeField()
        field.insertText("@tabs a")
        await model.waitForPendingResults()
        withExtendedLifetime(coordinator) {}
        XCTAssertNotNil(model.activeScope)
        XCTAssertEqual(field.text, "a")

        field.deleteBackward()
        XCTAssertEqual(field.text, "")
        XCTAssertNotNil(model.activeScope)

        field.deleteBackward()
        XCTAssertNil(model.activeScope)
    }

    func testATypedTabRunsTheTabChainAndPastedTextWithATabIsKept() async throws {
        let (field, model, coordinator) = try makeField()
        field.insertText("@tabs")
        await model.waitForPendingResults()
        withExtendedLifetime(coordinator) {}
        let end = NSRange(location: 5, length: 0)

        XCTAssertTrue(coordinator.textField(field, shouldChangeCharactersIn: end, replacementString: "a\tb"))
        XCTAssertNil(model.activeScope)
        XCTAssertFalse(coordinator.textField(field, shouldChangeCharactersIn: end, replacementString: "\t"))
        await model.waitForPendingResults()

        XCTAssertNotNil(model.activeScope)
        XCTAssertEqual(field.text, "")
    }

    /// A field with the keyboard, in a window, over a palette with one tab.
    private func makeField() throws -> (Field.CompletionField, BrowserCommandPaletteModel, Field.Coordinator) {
        let tab = TabState.Seed(title: "Example", url: URL(string: "https://example.com/path"), placement: .current)
        let space = SpaceState.Seed(name: "Current", symbol: "globe", accent: .indigo, folders: [], tabs: [tab])
        let browser = BrowserStore(
            seed: SessionState.Seed(spaces: [space]), showing: space.id, tabs: [space.id: tab.id])
        let model = BrowserCommandPaletteModel(
            browser: browser, space: browser.spaceModel(space.id), selectedTabID: tab.id, initialQuery: "",
            commands: nil, fetchSuggestions: { _ in Data() }, isSourceAvailable: { _ in true }, dismiss: {})
        let coordinator = Field.Coordinator(model: model)
        let field = Field(model: model, presentation: .overlay, identifier: "palette", focused: true)
            .makeField(coordinator: coordinator)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        window.rootViewController?.view.addSubview(field)
        field.frame = CGRect(x: 20, y: 100, width: 300, height: 44)
        self.window = window
        XCTAssertTrue(field.becomeFirstResponder())
        return (field, model, coordinator)
    }
}
