using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses what the selected tab and the selected pin are drawn on.
public sealed record ChooseSelectedTabStyle(SelectedTabStyle Style) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { Tabs = appearance.Tabs with { SelectedTabStyle = Style } });

    #endregion
}
