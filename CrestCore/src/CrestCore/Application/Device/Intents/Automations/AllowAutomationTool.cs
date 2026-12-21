using CrestCore.Application;

namespace CrestCore.Contracts;

/// Lets automations run `Tool` on its site from now on without asking, after
/// the person allowed it. Refused with `InvalidAutomationTool` for a tool no
/// page could offer.
public sealed record AllowAutomationTool(AutomationTool Tool) : AutomationIntent {
    #region Actions - Device

    internal override void Apply(Device device, DeviceTurn turn) =>
        device.ReviseAgents(turn.Changes, preferences => preferences.Allowing(Tool));

    #endregion
}
