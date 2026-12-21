using CrestCore.Application;

namespace CrestCore.Contracts;

/// An automation, such as a shortcut, starts or ends a run in tab `TabId`,
/// whose page memory pressure and cleanup leave loaded while one runs there.
/// Refused with `AutomationTabUnavailable` when a run starts in a tab
/// automations may not use.
public sealed record HoldAutomationTab(Guid TabId, bool Held) : AutomationIntent {
    #region Actions - Device

    internal override void Apply(Device device, DeviceTurn turn) => device.HoldForAutomation(TabId, Held);

    #endregion
}
