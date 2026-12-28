using CrestCore.Application;

namespace CrestCore.Contracts;

/// Cancels this window's pending quit after its interface reloads or its
/// preparation fails. A quit that already settled changes nothing.
public sealed record CancelQuitPreparation(Guid RequestId) : CloseIntent(RequestId) {
    #region Actions - Closing

    internal override void Apply(ClosePreparations preparations, CoreTurn turn) =>
        preparations.CancelQuit(RequestId, turn);

    #endregion
}
