using CrestCore.Application;

namespace CrestCore.Contracts;

/// An edit of the page tools automations, such as shortcuts, may run on this
/// device without asking. Only a device that offers automations runs one;
/// any other refuses it with `AutomationsUnavailable`.
public abstract record AutomationIntent : Intent {
    #region Abstract Methods

    /// Runs the intent on the device, publishing what it changed to the turn's
    /// changes.
    internal abstract void Apply(Device device, DeviceTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override IReadOnlyList<Change> Route(CrestApp app) =>
        app.Turn(changes => app.Device.Handle(this, app.DeviceTurn(changes)));

    #endregion
}
