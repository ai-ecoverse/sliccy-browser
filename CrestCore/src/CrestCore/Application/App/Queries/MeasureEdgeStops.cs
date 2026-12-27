using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the edge along `Edge` of `Layout` may settle as a person drags it,
/// a wide side between `Least` and `Most` wide, where `Facts` say what the
/// window knows.
public sealed record MeasureEdgeStops(DeviceLayout Layout, LayoutEdge Edge, LayoutEditFacts Facts, double Least, double Most)
    : Query<LayoutEdgeStops> {
    #region Actions - Answering

    internal override LayoutEdgeStops Answer(CrestApp app) =>
        new LayoutEdgeTravel(Layout, Edge, Facts.In(app.Device.Platform.LayoutSizes), app.Device.CheckLayout).Stops(Least, Most);

    #endregion
}
