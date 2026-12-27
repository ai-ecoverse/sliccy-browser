import Foundation

// MARK: - Types

enum BrowserReaderModeAction: String, CaseIterable, Sendable {
    case availability
    case activate
    case deactivate
}

/// Engine-neutral Reader Mode bridge over any page whose main document can
/// evaluate Crest's core-owned Reader Mode script (WebKit or Chromium).
@MainActor
final class BrowserContentReaderModeDocument: BrowserReaderModeDocument {
    // MARK: - Types

    /// Runs `body` as the body of an async function with `arguments` bound as
    /// constants in the page's main document.
    typealias Evaluate = @MainActor (_ body: String, _ arguments: [String: Any]) async throws -> Any?

    // MARK: - Variables

    private let documentURL: @MainActor () -> URL?
    private let translation: BrowserPageTranslation
    private let evaluate: Evaluate

    var url: URL? { documentURL() }

    // MARK: - Initializers

    init(
        url: @escaping @MainActor () -> URL?,
        translation: BrowserPageTranslation,
        evaluate: @escaping Evaluate
    ) {
        documentURL = url
        self.translation = translation
        self.evaluate = evaluate
    }

    /// The main document of a page whose engine runs Crest's content scripting
    /// itself (such as Chromium).
    convenience init(
        mainFrameOf scripting: any BrowserPageContentScripting,
        url: @escaping @MainActor () -> URL?,
        translation: BrowserPageTranslation
    ) {
        self.init(url: url, translation: translation) { [weak scripting] body, arguments in
            try await scripting?.callAsyncJavaScriptInMainFrame(body, arguments: arguments)
        }
    }

    // MARK: - Actions - Reader Mode

    func prepareForReaderMode() async throws {
        try await translation.prepareForReaderMode()
    }

    func readerModeIsAvailable() async throws -> Bool {
        try await perform(.availability) as? Bool == true
    }

    func activateReaderMode() async throws {
        guard try await perform(.activate) as? Bool == true else {
            throw BrowserReaderModeError.articleUnavailable
        }
    }

    func deactivateReaderMode() async throws {
        guard try await perform(.deactivate) as? Bool == true else {
            throw BrowserReaderModeError.presentationFailed
        }
    }

    private func perform(_ action: BrowserReaderModeAction) async throws -> Any? {
        try await evaluate(
            BrowserReaderModeJavaScriptBridge.source,
            [
                "action": action.rawValue,
                "readerModeLabel": String(
                    localized: BrowserReaderModePresentation.accessibilityLabel
                ),
            ]
        )
    }
}
