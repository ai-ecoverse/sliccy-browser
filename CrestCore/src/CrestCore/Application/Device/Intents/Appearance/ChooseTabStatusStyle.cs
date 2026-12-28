using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how a tab shows a status its page is in.
public sealed record ChooseTabStatusStyle(TabStatusStyle Style) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { Tabs = appearance.Tabs with { StatusStyle = Style } });

    #endregion
}
