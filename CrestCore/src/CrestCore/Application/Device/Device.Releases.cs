using CrestCore.Contracts;

namespace CrestCore.Application;

/// The release this device launched last, which the device store keeps, and
/// the release whose notes a launch that follows an update shows in the first
/// window that asks. A device that has not completed setup shows none, and
/// neither does a launch of the same or an earlier release, a platform whose
/// store says what changed (`UpdateRules.OpensReleaseNotesAfterUpdate`), or a
/// person who turned them off (`AppPreferences.OpensReleaseNotesAfterUpdate`).
internal sealed partial class Device {
    #region Variables

    /// The release this device launched last, or null before a release that
    /// keeps it launched here.
    private string? launchedRelease;
    /// The release whose notes this launch shows, until a window takes them.
    private string? releaseNotesDue;

    #endregion

    #region Actions - Releases

    /// This launch runs the release `version`, which the device store keeps
    /// as the one launched last. On a device that completed setup, on a
    /// platform that opens release notes after an update, its notes are due
    /// when it follows an update: a later release than the one launched
    /// before, or any release where none was kept, since the releases before
    /// this one kept none.
    internal void NoteLaunchRelease(string version) {
        ArgumentNullException.ThrowIfNull(version);
        lock (gate) {
            var previous = launchedRelease;
            if (previous == version) return;
            launchedRelease = version;
            bool followsUpdate = previous is null || ReleaseVersion.IsLater(version, previous);
            bool opensNotes = setupCompleted && platform.Updates.OpensReleaseNotesAfterUpdate;
            releaseNotesDue = opensNotes && followsUpdate ? version : null;
            storage?.EnqueueDevice(Records());
        }
    }

    /// The release whose notes this launch still has to show, which a failed
    /// tab creation leaves pending. The choice is read here, once a window is
    /// open and the saved preferences are too, and notes the person turned off
    /// stay gone for this launch.
    internal string? PendingReleaseNotes() {
        bool wanted = (PersistentPreferences() ?? AppPreferences.Default).OpensReleaseNotesAfterUpdate;
        lock (gate) {
            if (!wanted) releaseNotesDue = null;
            return releaseNotesDue;
        }
    }

    /// The release whose notes this launch shows, for the first window that
    /// asks; null for every other one, and when no notes are due or wanted.
    internal string? TakeReleaseNotes() {
        if (PendingReleaseNotes() is null) return null;
        lock (gate) {
            var due = releaseNotesDue;
            releaseNotesDue = null;
            return due;
        }
    }

    #endregion
}
