using CrestCore.Contracts;

namespace CrestCore.Application;

/// The notices Crest says once on this device, which the device store keeps
/// so no later launch says one again, and those a launch says in its first window.
internal sealed partial class Device {
    #region Variables

    /// The notices this device has said, of those it says once.
    private readonly HashSet<ToastNotice> saidNotices = [];

    /// The notices the launch has for the person, until there is a window to
    /// say them in.
    private readonly List<ToastNotice> waitingNotices = [];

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

    /// Has the first saved window that opens say `notice`.
    internal void SayInNextWindow(ToastNotice notice) {
        lock (gate) waitingNotices.Add(notice);
    }

    /// Publishes each notice that waited for a window. The caller holds the gate.
    internal void SayWaiting(ChangeFeed changes) {
        foreach (var notice in waitingNotices) changes.Publish(new NoticeDue(notice));
        waitingNotices.Clear();
    }

    #endregion
}
