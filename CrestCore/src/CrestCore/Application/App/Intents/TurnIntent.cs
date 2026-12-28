using CrestCore.Application;

namespace CrestCore.Contracts;

/// An intent that runs in one of the app's turns, under its lock. What it does
/// is its `Run`, so a turn already under way commits it the same way the host
/// sends it, with its own guard.
public abstract record TurnIntent : Intent {
    #region Abstract Methods

    /// Runs the intent in `turn`, publishing what it changed to the turn's
    /// changes and handing the turn the engine commands it causes.
    internal abstract void Run(CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override IReadOnlyList<Change> Route(CrestApp app) => app.Turn(Run);

    #endregion
}
