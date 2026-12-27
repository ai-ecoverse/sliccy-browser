using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses which tabs wear a border in their color.
public sealed record ChooseTabBorders(TabBorderScope Scope) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { Tabs = appearance.Tabs with { Borders = Scope } });

    #endregion
}
