import Foundation

/// The host operations and shortcut labels that the core cannot present itself.
@MainActor
struct BrowserCommandPaletteCommandRegistry {
    // MARK: - Static Variables

    private static var aliasesByLocale: [Locale: PaletteTextAliases] = [:]

    // MARK: - Variables

    var shortcut: (ShortcutCommand) -> BrowserShortcut? = { _ in nil }
    var perform: (ShortcutCommand) -> Bool
    var openSettings: (BrowserSettingsDestination) -> Bool = { _ in false }
    var switchSpace: (UUID) -> Bool = { _ in false }
    var reopenArchivedTab: (UUID) -> Bool = { _ in false }
    var copy: (String) -> Void = { _ in }

    var externalApplicationName: (String) -> String? = { _ in nil }
    var openExternalApplication: @MainActor (BrowserCopiedLink, @escaping @MainActor () -> Bool) async throws -> Bool =
        { _, _ in false }

    // MARK: - Actions - Localization

    /// Supplies localized spellings for catalog identities. Ranking and availability belong to the core.
    static func aliases(for locale: Locale) -> PaletteTextAliases {
        if let cached = aliasesByLocale[locale] { return cached }

        let commands = ShortcutCommand.all.filter(\.offersInPalette).map { command in
            PaletteCommandAlias(
                command: command, title: command.title(locale: locale),
                sectionTitle: command.section.title(locale: locale))
        }
        let destinations = Dictionary(uniqueKeysWithValues: BrowserSettingsDestination.all.map { ($0.name, $0) })
        let settings = SettingsDestination.all.compactMap { identity -> PaletteSettingsAlias? in
            guard let destination = destinations[identity.name] else { return nil }
            return PaletteSettingsAlias(
                destination: identity, title: localized(destination.title, in: locale),
                terms: [destination.subtitle, destination.searchTerms].map { localized($0, in: locale) }
                    .joined(separator: " "))
        }
        let aliases = PaletteTextAliases(commands: commands, settings: settings)
        aliasesByLocale[locale] = aliases
        return aliases
    }

    private static func localized(_ resource: LocalizedStringResource, in locale: Locale) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
