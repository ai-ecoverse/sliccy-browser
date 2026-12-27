using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses the engine new pages use on this device; null restores the
/// composition's default. Existing pages keep their engines.
public sealed record SelectDefaultEngine(EngineKind? Engine) : TurnIntent {
    #region Actions - Device

    internal override void Run(CoreTurn turn) {
        var app = turn.App;
        if (Engine is not null && app.Engines.Registered(Engine) is null) throw new Rejected(new UnregisteredEngine(Engine));
        app.Device.PreferEngine(Engine, turn.Changes);
        app.Engines.Prefer(Engine);
        app.PublishEngines(turn.Changes.Publish);
    }

    #endregion
}
