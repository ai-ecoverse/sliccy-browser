namespace CrestCore.Contracts;

/// What the person's language calls everything a search can find by name,
/// which the platform's own catalog translates: the core shows these titles
/// and searches these words beside its own English ones. `Unassigned` holds
/// the words that find a command without keys.
public sealed record CatalogWords(IReadOnlyList<CommandWords> Commands, IReadOnlyList<CommandTagWords> Tags,
    IReadOnlyList<KeyNameWords> Keys, IReadOnlyList<FixedShortcutWords> FixedShortcuts, string Unassigned,
    IReadOnlyList<SettingsWords> Settings);

/// A command's title and its section's, with its short title and search terms
/// in one text.
public sealed record CommandWords(BrowserCommand Command, string Title, string SectionTitle, string SearchTerms);

/// A tag's title and search terms.
public sealed record CommandTagWords(CommandTag Tag, string Title, string SearchTerms);

/// How a key is read.
public sealed record KeyNameWords(KeyName Key, string SpokenName);

/// What the keys a platform keeps for itself do.
public sealed record FixedShortcutWords(FixedShortcut Shortcut, string Title);

/// The title and searchable text of a Settings destination.
public sealed record SettingsWords(SettingsDestination Destination, string Title, string Terms);
