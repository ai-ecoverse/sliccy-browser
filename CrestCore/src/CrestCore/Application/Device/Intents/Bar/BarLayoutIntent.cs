using CrestCore.Application;

namespace CrestCore.Contracts;

/// A change to how this device lays out its bar, or a platform starting that
/// asks for the bar. The device store keeps it and never syncs it. Nothing
/// happens on a platform whose bar no one arranges.
public abstract record BarLayoutIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device, publishing what it changed to the
    /// turn's changes.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => turn.App.Device.Handle(this, turn);

    #endregion
}
