using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

#region Types

/// The command and Settings catalogs that the offered engine capabilities allow.
internal sealed record PaletteCatalog(
    /// The capabilities the catalogs were built from.
    IReadOnlyList<EngineCapability> Offered,
    /// The commands available on this device.
    IReadOnlyList<SearchedCommand> Commands,
    /// The Settings pages available on this device.
    IReadOnlyList<PaletteSettingsPage> Pages);

#endregion

internal sealed partial class Device {
    #region Variables

    /// The most recently captured catalogs, read under the app lock.
    private PaletteCatalog? paletteCatalog;

    /// What the person's language calls every command, read under the app
    /// lock.
    private CommandVocabulary words = CommandVocabulary.English;

    #endregion

    #region Actions - Palette catalog

    /// Returns the catalogs, rebuilding them when the engine capabilities change.
    /// Between two commands that match a search equally the earlier leads: New
    /// Window leads Open Page in Private Window, and Clear Other Tabs leads
    /// what clears a site's data.
    internal PaletteCatalog PaletteCatalog(CrestApp app) {
        var engines = app.RegisteredEngines();
        if (paletteCatalog is { } catalog && catalog.Offered.SequenceEqual(engines.Offered)) return catalog;
        var commands = Engines.OfferedCommands(engines, Platform).Where(command => command.OffersInPalette);
        var settings = new SettingsCatalog().Answer(app).Offered
            .Where(destination => Platform.Palette.OffersExpandedAppearanceSettings || destination != SettingsDestination.MoreCustomization);
        return paletteCatalog = new(engines.Offered,
            [.. commands.Select(command => words[command])],
            [.. settings.Select(destination => {
                string own = $"{destination.Subtitle} {destination.SearchTerms}";
                return words.Settings[destination.Name].FirstOrDefault() is { } translated
                    ? new PaletteSettingsPage(destination.Name, translated.Title, $"{translated.Terms} {destination.Title} {own}")
                    : new PaletteSettingsPage(destination.Name, destination.Title, own);
            })]);
    }

    /// Names the catalogs as `named` does from now on.
    internal void UseWords(CatalogWords named) {
        ArgumentNullException.ThrowIfNull(named);
        words = new(named);
        paletteCatalog = null;
    }

    /// `command` under the names a person reads and is searched by.
    internal SearchedCommand Searched(BrowserCommand command) => words[command];

    /// What `text` finds in the shortcut settings among what `filter` lists, in
    /// the order of `BrowserCommand.All`, where the bindings come in the order
    /// that decides between two of them.
    internal ShortcutMatches FindShortcuts(string text, ShortcutFilter filter, IReadOnlyList<BrowserCommand> offered) {
        ShortcutsChanged shown;
        lock (gate) shown = Shortcuts(offered);
        var listed = BrowserCommand.All.Join(shown.Bindings, command => command, binding => binding.Command, (_, binding) => binding);
        return words.Find(text, filter.Listing([.. listed]), filter.Listing(shown.Fixed), platform);
    }

    /// Applies the command catalog's window availability rules to the current question.
    internal IReadOnlyList<SearchedCommand> PaletteCommands(Window window, NativeSessionAuthority workspace, PaletteCatalog catalog,
        CommandPageFacts? pageFacts, Page? page, Pages pages) {
        var facts = CommandFacts(window, workspace, pages);
        var commands = new List<SearchedCommand>();
        foreach (var entry in catalog.Commands) {
            if (entry.Command.WaitsInPaletteUntilAvailable && !entry.Command.IsAvailable(facts)) continue;
            var toggle = entry.Command.PageToggle(Platform, pageFacts, page);
            if (toggle?.CanRun == false) continue;
            commands.Add(toggle is null ? entry : entry.Switching(toggle.ActionTitle));
        }
        return commands;
    }

    #endregion
}
