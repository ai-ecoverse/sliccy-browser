#if os(visionOS)
    import Foundation

    // visionOS has no Apple Translation. These stand in for the framework's
    // session and language checker, which the module's own declarations
    // shadow: every language is unsupported, so no page offers translation,
    // and a session never translates.

    /// Apple's language checker, which knows no language on visionOS.
    final class LanguageAvailability: Sendable {
        // MARK: - Types

        enum Status: Sendable {
            case installed
            case supported
            case unsupported
        }

        // MARK: - Variables

        var supportedLanguages: [Locale.Language] {
            get async { [] }
        }

        // MARK: - Initializers

        init() {}

        init(preferredStrategy: TranslationSession.Strategy) {}

        // MARK: - Actions

        func status(from source: Locale.Language, to target: Locale.Language?) async -> Status {
            .unsupported
        }
    }

    /// Apple's translation session, which never translates on visionOS.
    final class TranslationSession: Sendable {
        // MARK: - Types

        enum Strategy: Sendable {
            case highFidelity
            case lowLatency
        }

        struct Configuration: Equatable, Sendable {
            var source: Locale.Language?
            var target: Locale.Language?
            var preferredStrategy: Strategy?
            private var version = 0

            mutating func invalidate() { version &+= 1 }
        }

        struct Request: Sendable {
            let sourceText: String
            let clientIdentifier: String?
        }

        struct Response: Sendable {
            let targetText: String
            let clientIdentifier: String?
        }

        // MARK: - Variables

        var isReady: Bool {
            get async { false }
        }

        // MARK: - Initializers

        init(installedSource: Locale.Language, target: Locale.Language?) {}

        init(installedSource: Locale.Language, target: Locale.Language?, preferredStrategy: Strategy) {}

        // MARK: - Actions

        func prepareTranslation() async throws { throw CancellationError() }

        func translate(batch: [Request]) -> AsyncThrowingStream<Response, Error> {
            AsyncThrowingStream { $0.finish(throwing: CancellationError()) }
        }

        func cancel() {}
    }
#endif
