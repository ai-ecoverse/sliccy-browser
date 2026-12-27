using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where everything in a wide touch window stands when it shows `Layout` at the
/// size and in the state `Facts` give. Nothing changes, so a window asks on
/// every frame of a resize, and the editor asks for the layout it draws.
public sealed record PlaceTouchWindow(DeviceLayout Layout, TouchWindowFacts Facts) : Query<TouchWindowPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override TouchWindowPlacement Answer(CrestApp app) => new TouchWindowPass(Layout, Facts).Run();

    #endregion
}
