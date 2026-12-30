using CrestCore.Application;

namespace CrestCore.Contracts;

/// Adds or edits a persistent website engine rule. PreviousOrigin identifies
/// the rule being edited when its website changes.
public sealed record EditEngineRule(SiteOrigin? PreviousOrigin, SiteOrigin Origin, EngineKind Engine) : TurnIntent {
    #region Actions - Device

    internal override void Run(CoreTurn turn) {
        if (turn.App.Engines.Registered(Engine) is null) throw new Rejected(new UnregisteredEngine(Engine));
        turn.App.Device.EditEngineRule(PreviousOrigin, Origin, Engine, turn.Changes);
    }

    #endregion
}
