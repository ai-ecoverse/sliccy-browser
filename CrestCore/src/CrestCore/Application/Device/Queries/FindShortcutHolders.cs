using CrestCore.Application;

namespace CrestCore.Contracts;

/// Who answers to `Keys` on this device: the commands that hold them, or that
/// they are a second chord of, and what the platform keeps them for.
public sealed record FindShortcutHolders(KeyCombination Keys) : Query<ShortcutHolders> {
    #region Actions - Answering

    internal override ShortcutHolders Answer(CrestApp app) =>
        app.Device.ShortcutHolders(Keys, Engines.OfferedCommands(app.RegisteredEngines(), app.Device.Platform));

    #endregion
}
