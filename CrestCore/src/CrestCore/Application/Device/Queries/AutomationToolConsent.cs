using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether an automation must ask the person before it runs the page tool
/// `ToolName` in tab `TabId`, whose page shows `Address` and says whether the
/// tool only reads. Read-only tools, and every tool of a pinned tab while it
/// shows its own site, run unasked; any other tool asks once for its site.
public sealed record AutomationToolConsent(Guid TabId, string Address, string ToolName, bool IsReadOnly)
    : Query<AutomationToolAccess> {
    #region Actions - Answering

    internal override AutomationToolAccess Answer(CrestApp app) =>
        app.Device.AutomationToolAccess(TabId, Address, ToolName, IsReadOnly);

    #endregion
}
