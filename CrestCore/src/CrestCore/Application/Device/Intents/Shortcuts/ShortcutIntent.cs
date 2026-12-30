using CrestCore.Application;

namespace CrestCore.Contracts;

/// An intent about this device's shortcut choices. The device store keeps
/// them beside the session, never in it, and they never sync. Only the
/// commands this device offers, those its default engine can perform, hold or
/// lose a chord.
public abstract record ShortcutIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device's shortcut choices, over the commands
    /// the turn says this device offers, publishing the bindings when any of
    /// them changed.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => turn.App.Device.Handle(this, turn);

    #endregion
}
