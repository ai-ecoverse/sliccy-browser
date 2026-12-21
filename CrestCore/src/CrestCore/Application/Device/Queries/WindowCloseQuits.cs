using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether this open window is the device's last full browsing window.
/// Saved, private and borrowed windows count. Quick Windows host pages
/// without opening a device window. The guide's practice runs inside a tab.
public sealed record WindowCloseQuits(Guid WindowId) : Query<bool> {
    #region Actions - Answering

    internal override bool Answer(CrestApp app) => app.Device.IsLastBrowsingWindow(WindowId);

    #endregion
}
