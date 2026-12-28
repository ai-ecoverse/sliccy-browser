using CrestCore.Application;

namespace CrestCore.Contracts;

/// Prepares to close the pages `PageIds` names, in that order.
public sealed record PrepareToClosePages(Guid RequestId, IReadOnlyList<Guid> PageIds) : CloseIntent(RequestId) {
    #region Actions - Closing

    internal override void Apply(ClosePreparations preparations, CoreTurn turn) =>
        preparations.Start(RequestId, quits: false, PageIds, turn);

    #endregion
}
