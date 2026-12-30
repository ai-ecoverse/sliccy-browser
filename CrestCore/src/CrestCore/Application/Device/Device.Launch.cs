using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Which windows a launch opens, and which one a window the person asks for
/// shows when none is open. The device store keeps the saved windows the next
/// launch reopens, back to front: opening a saved window puts it in front, and
/// closing one forgets it, unless the person agreed to quit, when every window
/// still open is one to reopen. Setup stands in front of them on a device that
/// has not completed it, or in a launch that forces it, until it finishes. A
/// quit waits for the Spaces being deleted whose data the engines still erase.
/// While a launch reopens its windows' pages, the device store counts it as
/// one that ended early, so the next launch knows when it did, and how many in
/// a row.
internal sealed partial class Device {
    #region Static Variables

    /// How many launches in a row end early before the next one loads no page.
    /// One may be a power cut; a second, which loaded only the tab each window
    /// shows, points at one of those pages.
    private const int EarlyEndsBeforeStartPage = 2;

    #endregion

    #region Variables

    /// The saved windows the next launch reopens, back to front.
    private readonly List<Guid> reopening = [];
    internal List<Guid> Reopening => reopening;
    /// The person agreed to quit, so the windows still open are the ones the
    /// next launch reopens, and closing them as the app goes forgets none.
    private bool quitAccepted;
    /// Setup finished during this run, which opens its launch gate whatever
    /// the launch forced.
    private bool setupFinishedThisRun;
    /// A launch is reopening its windows' pages: from when the platform starts
    /// showing them until they settle or the person agrees to quit.
    private bool reopeningPages;
    /// How many launches in a row ended while they reopened their windows'
    /// pages, should this one end now.
    private int earlyEnds;
    /// How many in a row ended so before this launch.
    private readonly int previousEarlyEnds;
    /// This launch's pages settled, so it did not end early.
    private bool pagesSettled;
    /// The previous launch ended while it was reopening its windows' pages.
    internal bool QuitWhileReopening => previousEarlyEnds > 0;
    /// Every window opens on the Start Page rather than the tab it showed,
    /// because the launches before this one kept ending early, on a platform
    /// that doesn't ask. It holds until this launch settles.
    internal bool HoldsBackEveryPage {
        get {
            lock (gate)
                return !pagesSettled && previousEarlyEnds >= EarlyEndsBeforeStartPage && !Platform.Tabs.AsksToReopenPages;
        }
    }
    /// The tabs of the persistent session loaded now, or still to load again.
    private IReadOnlyList<LoadedTab> loadedTabs;
    internal IReadOnlyList<LoadedTab> LoadedTabs => loadedTabs;
    /// Crest is ending, so the pages its closing windows let go of are still
    /// the ones the next launch loads.
    private bool keepsLoadedTabs;
    internal bool KeepsLoadedTabs => keepsLoadedTabs;

    #endregion

    #region Actions - Reopening

    /// The saved window `windowId` opened, so the next launch reopens it in
    /// front of the others. The caller holds the device lock.
    internal void Reopen(Guid windowId) {
        keepsLoadedTabs = false;
        if (reopening.Count > 0 && reopening[^1] == windowId) return;
        reopening.Remove(windowId);
        reopening.Add(windowId);
        storage?.EnqueueDevice(Records());
    }

    /// The window `windowId` closed, so the next launch does not reopen it,
    /// unless the person agreed to quit. The caller holds the device lock.
    internal void StopReopening(Guid windowId) {
        if (quitAccepted || !reopening.Remove(windowId)) return;
        storage?.EnqueueDevice(Records());
    }

    #endregion

    #region Actions - Reopening pages

    /// The platform starts showing the pages of the windows this launch
    /// reopens. The device store says so before this returns, so a launch that
    /// ends before they settle is known to the next one. Throws
    /// `StorageException` when the store cannot be written.
    internal void BeginReopeningPages() {
        lock (gate) {
            reopeningPages = true;
            earlyEnds = pagesSettled ? 1 : previousEarlyEnds + 1;
            storage?.SaveDevice(Records());
        }
    }

    /// The pages this launch reopened have settled.
    internal void FinishReopeningPages() {
        lock (gate) {
            if (!reopeningPages) return;
            reopeningPages = false;
            pagesSettled = true;
            earlyEnds = 0;
            storage?.EnqueueDevice(Records());
        }
    }

    /// Keeps `tabs` as the ones the next launch loads again, saved when they
    /// changed, unless Crest is ending.
    internal void KeepLoadedTabs(IReadOnlyList<LoadedTab> tabs) {
        lock (gate) {
            if (keepsLoadedTabs || loadedTabs.SequenceEqual(tabs)) return;
            loadedTabs = tabs;
            storage?.EnqueueDevice(Records());
        }
    }

    /// The last windows are going: the tabs loaded now are the ones the next
    /// launch loads again, and this one did not end while its pages opened.
    /// Answers whether they were still opening. The caller holds the device
    /// lock, and saves the records.
    internal bool EndLoading() {
        keepsLoadedTabs = true;
        bool opening = earlyEnds > 0;
        reopeningPages = false;
        earlyEnds = 0;
        return opening;
    }

    #endregion

    #region Actions - Quitting

    /// The person agreed to quit: the windows still open are the ones the next
    /// launch reopens, and a launch still reopening its pages did not end while
    /// they opened, which the device store says before this returns, since the
    /// app may end before the worker writes behind. When the store cannot be
    /// written now, the worker tries again.
    internal void AcceptQuit() {
        lock (gate) {
            quitAccepted = true;
            if (!EndLoading()) return;
            var records = Records();
            try {
                storage?.SaveDevice(records);
            } catch (StorageException) {
                storage?.EnqueueDevice(records);
            }
        }
    }

    /// The Spaces an attached workspace is deleting whose profile's data the
    /// engines are erasing now, as `erasing` says of each profile.
    internal IReadOnlyList<Guid> SpacesBeingDeleted(Func<Guid, bool> erasing) {
        ArgumentNullException.ThrowIfNull(erasing);
        NativeSessionAuthority[] attached;
        lock (gate) attached = [.. workspaces.Values];
        return [.. attached.SelectMany(workspace => workspace.Current.SpaceDeletions)
            .Where(deletion => erasing(deletion.ProfileId)).Select(deletion => deletion.SpaceId).Distinct()];
    }

    #endregion

    #region Actions - Launch

    /// The windows a launch opens, back to front: the saved windows the device
    /// store reopens, or with none of them, the one a window opened with none
    /// open shows.
    internal IReadOnlyList<Guid> LaunchWindows(IIdSource ids) {
        var windows = SavedWindowsForLaunch();
        return windows.Count > 0 ? windows : [ids.Next()];
    }

    /// The complete set of saved windows the native host could restore on
    /// launch, including the fallback record when no windows are reopening.
    internal IReadOnlyList<Guid> SavedWindowsForLaunch() {
        lock (gate) {
            var windows = reopening.Where(saved.ContainsKey).ToList();
            if (windows.Count > 0) return windows;
            return LastWindowToOpen() is { } last ? [last] : [];
        }
    }

    /// The window a window the person asks for shows when none over the
    /// persistent session is open: the saved window used last that is not
    /// open, or a new one. The caller holds the device lock.
    internal Guid WindowToOpen(IIdSource ids) => LastWindowToOpen() ?? ids.Next();

    private Guid? LastWindowToOpen() =>
        saved.Values.Where(record => !open.ContainsKey(record.Id)).MaxBy(record => record.Used)?.Id;

    /// The frontmost of `stacked`, the windows as the platform stacks them,
    /// frontmost first, that the device has open over the persistent session,
    /// with the Space it shows; null when none is. A private window, a
    /// torn-off tab's and one the device does not have open are passed over.
    internal (Guid Id, Guid ShownSpaceId)? FrontWindow(IReadOnlyList<Guid> stacked) {
        ArgumentNullException.ThrowIfNull(stacked);
        // The persistent workspace is read before the device lock is taken for the windows.
        if (Persistent() is not (var workspaceId, _)) return null;
        lock (gate) return Frontmost(workspaceId, stacked) is { } window ? (window.Id, window.ShownSpaceId) : null;
    }

    /// The frontmost of `stacked` that the device has open over the
    /// persistent session and that shows `spaceId`, or null when none does.
    internal Guid? FrontWindowShowing(Guid spaceId, IReadOnlyList<Guid> stacked) {
        ArgumentNullException.ThrowIfNull(stacked);
        if (Persistent() is not (var workspaceId, _)) return null;
        lock (gate)
            return stacked.Select(id => open.GetValueOrDefault(id)).OfType<Window>()
                .FirstOrDefault(window => window.WorkspaceId == workspaceId && window.ShownSpaceId == spaceId)?.Id;
    }

    /// The frontmost of `stacked` that the device has open over `workspaceId`,
    /// or null when none is.
    internal Guid? FrontWindowOver(Guid workspaceId, IReadOnlyList<Guid> stacked) {
        ArgumentNullException.ThrowIfNull(stacked);
        lock (gate) return Frontmost(workspaceId, stacked)?.Id;
    }

    /// The frontmost of `stacked` open over `workspaceId`. The caller holds the
    /// device lock.
    private Window? Frontmost(Guid workspaceId, IReadOnlyList<Guid> stacked) =>
        stacked.Select(id => open.GetValueOrDefault(id)).OfType<Window>().FirstOrDefault(window => window.WorkspaceId == workspaceId);

    /// The Space the saved window `windowId`, not open yet, would open on over
    /// `session`: the one its record shows while that stays, else the launch
    /// Space. Null while every Space is going.
    internal Guid? OpeningSpace(Guid windowId, SessionState session) {
        Guid? kept;
        lock (gate) kept = saved.GetValueOrDefault(windowId)?.ShownSpaceId;
        return kept is { } space && Available(session, space) is not null ? space : Window.LaunchSpace(session)?.Id;
    }

    /// The setup a launch in `environment` on `platform` opens in front of its
    /// windows, or null when it opens none: first-run setup, until it finishes
    /// in this run, on a device that has not completed it or in a launch that
    /// forces it.
    internal SetupEntry? LaunchSetup(LaunchEnvironment environment, DevicePlatform platform) {
        ArgumentNullException.ThrowIfNull(environment);
        ArgumentNullException.ThrowIfNull(platform);
        lock (gate)
            return !setupFinishedThisRun && (platform.ForcesSetup(environment) || !setupCompleted) ? SetupEntry.FirstRun : null;
    }

    #endregion
}
