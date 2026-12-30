using CrestCore.Application;

namespace CrestCore.Contracts;

/// The Spaces of the person's own session automations, such as shortcuts,
/// may show, locked ones among them; never a private window's, a borrowed
/// workspace's or one being deleted.
public sealed record AutomationSpaces : Query<AutomationSpaceList> {
    #region Actions - Answering

    internal override AutomationSpaceList Answer(CrestApp app) => app.Device.AutomationSpaces();

    #endregion
}
