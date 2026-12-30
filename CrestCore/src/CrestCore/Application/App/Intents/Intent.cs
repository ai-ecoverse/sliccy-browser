using CrestCore.Application;

namespace CrestCore.Contracts;

/// A request to change the core's state. The core answers it with the changes
/// it caused, or refuses it with one rejection.
public abstract record Intent {
    #region Abstract Methods

    /// Runs the intent in `app` and answers the changes it published. Most
    /// run in one of the app's turns, as a `TurnIntent` does; the filter lists'
    /// and the cloud transport's do their work before or without one.
    internal abstract IReadOnlyList<Change> Route(CrestApp app);

    #endregion
}
