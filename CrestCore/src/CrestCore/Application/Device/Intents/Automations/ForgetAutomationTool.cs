using CrestCore.Application;

namespace CrestCore.Contracts;

/// Asks the person again before automations next run `Tool` on its site.
public sealed record ForgetAutomationTool(AutomationTool Tool) : AutomationIntent {
    #region Actions - Device

    internal override void Apply(Device device, DeviceTurn turn) =>
        device.ReviseAgents(turn.Changes, preferences => preferences.Forgetting(Tool));

    #endregion
}
