using CrestCore.Application;

namespace CrestCore.Contracts;

/// Names every command, tag, key and Settings destination in the person's
/// language, for the palette, the layout's list of actions and the shortcut
/// settings to show and search. A platform sends it at launch and when the
/// language changes, so no search carries names of its own. Until then, and on
/// a platform that never sends it, the catalog's own names stand. It is never
/// saved and publishes nothing.
public sealed record UseCatalogWords(CatalogWords Words) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.App.Device.UseWords(Words);

    #endregion
}
