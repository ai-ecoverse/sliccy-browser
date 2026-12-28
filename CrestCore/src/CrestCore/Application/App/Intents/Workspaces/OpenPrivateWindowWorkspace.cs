using CrestCore.Application;

namespace CrestCore.Contracts;

/// Opens or resumes the workspace of the native private frame. Opening a
/// different frame also ends a private session whose close went unreported.
public sealed record OpenPrivateWindowWorkspace(Guid WindowId) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.App.OpenPrivateWindowWorkspace(WindowId, turn);

    #endregion
}
