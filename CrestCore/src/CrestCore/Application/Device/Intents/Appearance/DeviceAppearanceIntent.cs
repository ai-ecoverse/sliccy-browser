using CrestCore.Application;

namespace CrestCore.Contracts;

/// A change to how Crest looks on this device, or the appearance an installed
/// release kept for it. The device store keeps it and never syncs it.
public abstract record DeviceAppearanceIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device, publishing what it changed to the
    /// turn's changes.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => turn.App.Device.Handle(this, turn);

    #endregion
}
