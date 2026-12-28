using CrestCore.Application;

namespace CrestCore.Contracts;

/// Opens a disposable window over a borrowed Space or republishes the
/// workspace and window for a native frame whose interface reloaded.
public sealed record OpenBorrowedWindow(Guid WindowId, Guid WorkspaceId, Guid SpaceId, Guid ProfileId) : TurnIntent {
    #region Actions - App

    internal override void Run(CoreTurn turn) => turn.App.OpenBorrowedWindow(WindowId, WorkspaceId, SpaceId, ProfileId, turn);

    #endregion
}
