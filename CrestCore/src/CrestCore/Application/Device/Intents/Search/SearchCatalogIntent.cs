using CrestCore.Application;

namespace CrestCore.Contracts;

/// An edit of this device's search catalog, which the device store keeps and
/// never syncs.
public abstract record SearchCatalogIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device's catalog, publishing it when it changed.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.App.Device.Handle(this, turn);

    #endregion
}
