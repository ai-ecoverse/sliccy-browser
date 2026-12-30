using CrestCore.Application;

namespace CrestCore.Contracts;

/// Removes a persistent website rule so its new pages follow the default.
public sealed record ForgetEngineRule(SiteOrigin Origin) : TurnIntent {
    #region Actions - Device

    internal override void Run(CoreTurn turn) => turn.App.Device.ForgetEngineRule(Origin, turn.Changes);

    #endregion
}
