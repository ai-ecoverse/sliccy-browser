using CrestCore.Contracts;

namespace CrestCore.Domain;

/// The captured inputs to palette ranking, after applying its surface and narrowing.
internal sealed record PaletteRankingInput(string Text, IReadOnlyList<SearchedCommand> Commands,
    IReadOnlyList<PaletteSettingsPage> SettingsPages, IReadOnlyList<string> Remote, SearchProvider? Provider,
    PaletteScope? Scope, bool AllowsCompletion, string? Pasteboard, string? ExternalApplicationName = null);

/// Settings text authorized by the core's catalog.
internal sealed record PaletteSettingsPage(string Name, string Title, string Terms);
