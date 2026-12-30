using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the edge along `Edge` of `Layout` may settle as a person drags it,
/// where `Facts` say what the window knows.
public sealed record MeasureEdgeStops(DeviceLayout Layout, LayoutEdge Edge, LayoutEditFacts Facts) : Query<LayoutEdgeStops> {
    #region Actions - Answering

    internal override LayoutEdgeStops Answer(CrestApp app) {
        var room = Facts.In(app.Device.Platform.LayoutSizes);
        var buttons = app.Device.Platform.WindowButtons;
        var measuring = new LayoutMeasuring(Layout, room.Columns, buttons.CornerWidth, buttons.GrabWidth);
        return new LayoutEdgeTravel(Layout, Edge, room, measuring, app.Device.CheckLayout).Stops;
    }

    #endregion
}
