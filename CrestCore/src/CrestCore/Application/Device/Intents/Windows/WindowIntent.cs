using CrestCore.Application;

namespace CrestCore.Contracts;

/// An intent about what one of this device's windows shows. The device owns
/// every window and what it shows; the session never holds any of it.
public abstract record WindowIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the device's windows, publishing what it changed to
    /// the turn's changes.
    internal abstract void Apply(Device device, CoreTurn turn);

    #endregion

    #region Actions - Routing

    /// A window that comes to show a page whose renderer stopped while nobody
    /// saw it brings the page back.
    internal sealed override void Run(CoreTurn turn) {
        var app = turn.App;
        app.Device.Handle(this, turn);
        app.Pages.RecoverShown(turn);
    }

    #endregion
}
