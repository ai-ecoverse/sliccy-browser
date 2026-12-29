using CrestCore.Application;

namespace CrestCore.Contracts;

/// The app went to the background, where nobody sees any of its windows, or
/// came back from it, as `InBackground` says. A device whose system ends the
/// renderers of an app in the background reports it once every window is
/// there, and as soon as one no longer is. Until the first report the core
/// takes the app to be in the foreground.
public sealed record ReportAppBackground(bool InBackground) : PageIntent {
    #region Actions - Pages

    /// A page a window shows whose renderer stopped meanwhile comes back with
    /// the app.
    internal override void Apply(Pages pages, CoreTurn turn) => pages.FollowApp(InBackground, turn);

    #endregion
}
