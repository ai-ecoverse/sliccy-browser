using CrestCore.Contracts;

namespace CrestCore.Application;

/// The notices Crest says once on this device, which the device store keeps
/// so no later launch says one again.
internal sealed partial class Device {
    #region Variables

    /// The notices this device has said, of those it says once.
    private readonly HashSet<ToastNotice> saidNotices = [];

    #endregion

    #region Actions - Notices

    /// Publishes `notice` as due the first time on this device, and never
    /// again. A write that fails leaves it said for the rest of the launch.
    internal void SayOnce(ToastNotice notice, ChangeFeed changes) {
        lock (gate) {
            if (!saidNotices.Add(notice)) return;
            storage?.EnqueueDevice(Records());
            changes.Publish(new NoticeDue(notice));
        }
    }

    #endregion
}
