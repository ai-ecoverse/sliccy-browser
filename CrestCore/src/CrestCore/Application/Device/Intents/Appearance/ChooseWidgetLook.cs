using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how the widget deck shows its widgets, compact or full.
public sealed record ChooseWidgetLook(WidgetLook Look) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { WidgetLook = Look });

    #endregion
}
