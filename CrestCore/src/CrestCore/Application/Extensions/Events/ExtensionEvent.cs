using CrestCore.Application;

namespace CrestCore.Contracts;

/// What an engine reports about the extensions of a profile, or about an
/// install the core asked of it. A report about an install the core no longer
/// runs, or that another engine runs, changes nothing.
public abstract record ExtensionEvent : EngineEvent {
    #region Abstract Methods

    /// Applies what `engine` reported to the app's extensions.
    internal abstract void Apply(Extensions extensions, Engine engine, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn, Engine engine) =>
        turn.App.Extensions.Report(this, engine, turn);

    #endregion
}
