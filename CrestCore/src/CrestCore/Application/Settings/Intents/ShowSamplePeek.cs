using CrestCore.Application;

namespace CrestCore.Contracts;

/// Floats a sample Peek over the Settings the person is using, as the Mac's
/// Test Peek button does, so they can try the Peek they chose. The window in
/// use performs it, through `PresentSamplePeek`.
public sealed record ShowSamplePeek : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.Changes.Publish(new PlatformActionRequested(WindowId: null, new PresentSamplePeek()));

    #endregion
}
