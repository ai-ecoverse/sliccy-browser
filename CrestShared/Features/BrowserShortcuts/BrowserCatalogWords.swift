import Foundation

/// Hands the core what the person's language calls every command, tag, key and
/// Settings page, once at launch and again when the language changes, so the
/// palette, the layout's actions and the shortcut settings show and search
/// those names without sending them with each question.
@MainActor
final class BrowserCatalogWords {
    // MARK: - Static Variables

    private static let log = DiagnosticLog.shortcuts

    // MARK: - Variables

    private let core: CrestCore
    private var languageChanges: Task<Void, Never>?

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
        let changes = NotificationCenter.default.notifications(named: NSLocale.currentLocaleDidChangeNotification)
        languageChanges = Task { [weak self] in
            await self?.send()
            for await _ in changes { await self?.send() }
        }
    }

    // MARK: - Actions - Sending

    /// Reads the words away from the main thread, then sends them.
    private func send() async {
        let words = await Task.detached(priority: .userInitiated) { CatalogWords(in: .current) }.value
        do {
            try core.send(UseCatalogWords(words: words))
        } catch {
            Self.log.error("The core could not take the catalog's words: \(DiagnosticLog.describe(error))")
        }
    }
}

extension CatalogWords {
    /// The words the string catalog holds for `locale`.
    fileprivate nonisolated init(in locale: Locale) {
        func words(_ resources: LocalizedStringResource?...) -> String {
            resources.compactMap(\.self).map { BrowserShortcutLocalization.string($0, locale: locale) }
                .joined(separator: " ")
        }
        self.init(
            commands: BrowserCommand.all.map {
                CommandWords(
                    command: $0, title: $0.title(locale: locale), sectionTitle: $0.section.title(locale: locale),
                    searchTerms: words($0.shortTitle, $0.searchTerms))
            },
            tags: CommandTag.all.map {
                CommandTagWords(tag: $0, title: words($0.title), searchTerms: words($0.searchTerms))
            },
            keys: KeyName.all.map { KeyNameWords(key: $0, spokenName: words($0.spokenName)) },
            fixedShortcuts: FixedShortcut.all.map { FixedShortcutWords(shortcut: $0, title: words($0.title)) },
            unassigned: BrowserShortcutLocalization.string("unassigned none no shortcut", locale: locale),
            settings: SettingsDestination.all.map {
                SettingsWords(destination: $0, title: words($0.title), terms: words($0.subtitle, $0.searchTerms))
            })
    }
}
