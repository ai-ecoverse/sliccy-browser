using CrestCore.Application;

namespace CrestCore.Contracts;

/// Opens Crest Setup starting on `Entry`, as Advanced's Setup actions do. The
/// window in use performs it, through `PresentSetup`.
public sealed record OpenSetup(SetupEntry Entry) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) {
        ArgumentNullException.ThrowIfNull(Entry);
        turn.Changes.Publish(new PlatformActionRequested(WindowId: null, new PresentSetup(Entry)));
    }

    #endregion
}
