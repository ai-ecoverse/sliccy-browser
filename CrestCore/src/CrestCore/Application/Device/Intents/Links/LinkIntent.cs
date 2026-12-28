using CrestCore.Application;

namespace CrestCore.Contracts;

/// An edit of this device's link preferences, which the device store keeps.
public abstract record LinkIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device's link preferences, publishing them to
    /// the turn's changes when they changed.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => turn.App.Device.Handle(this, turn);

    #endregion
}
