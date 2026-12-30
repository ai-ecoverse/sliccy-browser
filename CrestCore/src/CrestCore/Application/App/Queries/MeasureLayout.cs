using CrestCore.Application;

namespace CrestCore.Contracts;

/// How narrow `Layout`'s page and sides may stand on columns `ColumnGap`
/// apart. Nothing changes, so a window and an editor ask as they draw.
public sealed record MeasureLayout(DeviceLayout Layout, double ColumnGap) : Query<LayoutMeasures> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutMeasures Answer(CrestApp app) =>
        new LayoutMeasuring(Layout, app.Device.Platform.LayoutSizes.Columns(ColumnGap), app.Device.Platform.WindowButtons.CornerWidth,
            app.Device.Platform.WindowButtons.GrabWidth).Measures();

    #endregion
}
