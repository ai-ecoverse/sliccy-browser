using CrestCore.Application;

namespace CrestCore.Contracts;

/// What `Text` finds in the shortcut settings among what `Filter` lists, by
/// name, by keys or by having none, in the settings' order: all of it while
/// the text is empty.
[RefreshedBy(typeof(ShortcutsChanged))]
public sealed record FindShortcuts(string Text, ShortcutFilter Filter) : Query<ShortcutMatches> {
    #region Actions - Answering

    internal override ShortcutMatches Answer(CrestApp app) =>
        app.Device.FindShortcuts(Text, Filter, Engines.OfferedCommands(app.RegisteredEngines(), app.Device.Platform));

    #endregion
}
