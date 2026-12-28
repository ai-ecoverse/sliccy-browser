using CrestCore.Application;

namespace CrestCore.Contracts;

/// Work authorized for a document shown by Site Controls.
public abstract record SiteControlsIntent(SiteControlTarget Target) : TurnIntent {
    #region Abstract Methods

    /// Commits in the same turn that validated the document.
    internal abstract void Apply(CrestApp app, Page page, ChangeFeed changes);

    #endregion

    #region Actions - Routing

    /// Refuses before any work if the window, page, document or origin changed.
    internal sealed override void Run(CoreTurn turn) => Apply(turn.App, Target.Require(turn.App), turn.Changes);

    #endregion
}
