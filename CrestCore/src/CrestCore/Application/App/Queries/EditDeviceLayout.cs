using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Layout` as `Edit` leaves it, and the first rule that breaks, where
/// `Facts` say what the device knows. Nothing changes, so an editor asks
/// while a piece is dragged or sized, before it keeps the change.
public sealed record EditDeviceLayout(DeviceLayout Layout, LayoutEdit Edit, LayoutEditFacts Facts) : Query<LayoutEdited> {
    #region Actions - Answering

    internal override LayoutEdited Answer(CrestApp app) {
        var edited = Edit.Applied(Layout, Facts.In(app.Device.Platform.LayoutSizes), app.Device.CheckLayout);
        return new(edited, app.Device.CheckLayout(edited));
    }

    #endregion
}
