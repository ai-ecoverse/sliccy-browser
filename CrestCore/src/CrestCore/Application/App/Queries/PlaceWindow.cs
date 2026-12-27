using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where everything in a window stands when it shows `Layout` at the size
/// and in the state `Facts` give: each edge, corner and component, and the
/// page. Nothing changes, so a window asks on every frame of a resize, and
/// the layout editor asks for the layout it draws.
public sealed record PlaceWindow(DeviceLayout Layout, WindowFacts Facts) : Query<WindowPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override WindowPlacement Answer(CrestApp app) =>
        new WindowLayoutPass(Layout, Facts, app.Device.Platform.WindowButtons, app.Device.Platform.LayoutSizes).Run();

    #endregion
}
