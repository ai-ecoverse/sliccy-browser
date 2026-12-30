using CrestCore.Application;

namespace CrestCore.Contracts;

/// The platform's interface reads `Direction`, which it reports once it knows
/// and whenever that changes. Until then the core takes it to read left to
/// right. A default key that is ← or → goes the way it points, so in a
/// right-to-left interface the commands for what comes before and after trade
/// them. A chord the person chose stays as they pressed it.
public sealed record ReportLayoutDirection(InterfaceLayoutDirection Direction) : ShortcutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ReadShortcuts(turn, Direction);

    #endregion
}
