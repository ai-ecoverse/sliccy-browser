using CrestCore.Application;

namespace CrestCore.Contracts;

/// The tabs automations, such as shortcuts, may use now: each tab that shows
/// a web page in an unlocked Space of the person's own session, never a
/// private window's, a borrowed workspace's or one being deleted.
public sealed record AutomationTabs : Query<AutomationTabList> {
    #region Actions - Answering

    internal override AutomationTabList Answer(CrestApp app) => app.Device.AutomationTabs();

    #endregion
}
