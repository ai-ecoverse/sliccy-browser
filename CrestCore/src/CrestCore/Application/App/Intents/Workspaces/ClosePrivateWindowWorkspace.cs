using CrestCore.Application;

namespace CrestCore.Contracts;

/// Ends the private session for the native frame that is closing. The core
/// releases the workspace and all of its pages and asks the engines to erase
/// its profiles, including profiles that never had a page in this frame.
public sealed record ClosePrivateWindowWorkspace(Guid WindowId) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.App.ClosePrivateWindowWorkspace(WindowId, turn);

    #endregion
}
