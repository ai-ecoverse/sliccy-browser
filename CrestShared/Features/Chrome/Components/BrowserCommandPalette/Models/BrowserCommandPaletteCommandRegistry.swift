import Foundation

/// The host operations and shortcut keys that the core cannot present itself.
@MainActor
struct BrowserCommandPaletteCommandRegistry {
    // MARK: - Variables

    /// The keys a command has now, as the platform writes them: none for a
    /// command without any, or where the palette shows none.
    var keyCaps: (BrowserCommand) -> [KeyCap] = { _ in [] }
    var perform: (BrowserCommand) -> Bool
    var openSettings: (BrowserSettingsDestination) -> Bool = { _ in false }
    var switchSpace: (UUID) -> Bool = { _ in false }
    var reopenArchivedTab: (UUID) -> Bool = { _ in false }
    var copy: (String) -> Void = { _ in }

    var externalApplicationName: (String) -> String? = { _ in nil }
    var openExternalApplication: @MainActor (BrowserCopiedLink, @escaping @MainActor () -> Bool) async throws -> Bool =
        { _, _ in false }
}
