using CrestCore.Application;

namespace CrestCore.Contracts;

/// An intent about the pages this device hosts: which tab or transient request
/// owns each, and which engine hosts it. The platform names each page with an
/// identity it makes, which does not depend on the engine.
public abstract record PageIntent : TurnIntent {
    #region Abstract Methods

    /// Runs the intent on the pages this device hosts, publishing what it
    /// changed to the turn's `Changes` and handing the engine commands it
    /// causes to the turn's `Issue`.
    internal abstract void Apply(Pages pages, CoreTurn turn);

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) => turn.Pages.Handle(this, turn);

    #endregion
}
