using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The managed account's Space, which this storage keeps apart in a store of
/// its own; see `ManagedSpaceStore`. The session every caller hands over holds
/// it like any other, and each save splits it off, so the library, its
/// recovery checkpoint and the copy older versions open never do.
///
/// A save that changes both writes two libraries, one after the other: each
/// is saved whole or not at all, but a crash between them leaves the managed
/// Space one save behind. Neither can hold half of a move, since no tab or
/// folder ever moves between them. Making the Space and erasing it come before
/// the library, and every other change after it, so a store that can't be
/// written holds up nothing else.
internal sealed partial class SessionStorage {
    #region Variables

    /// The managed Space's store once the host asked for it, or null while it
    /// did not or there is none. Guarded by the writer lock.
    private ManagedSpaceStore? managed;

    /// How the platform stands a window's buttons, as the store's library is opened with.
    private WindowButtonsRule managedButtons = WindowButtonsRule.Leading;

    /// The oldest file revision the managed Space's store could not take, or
    /// null while it holds everything. Guarded by the queue lock.
    private ulong? managedSince;

    /// The managed Space as its store answered it last, which a session's
    /// intent reads without the writer lock.
    private volatile ManagedSpacePart? managedSpace;
    internal ManagedSpacePart? ManagedSpace => managedSpace;

    #endregion

    #region Actions - Managed Space

    /// Opens the managed Space's store, unless it is open, and answers the
    /// Space with what the device keeps of it, or null when there is none, or,
    /// unless `opens`, none whose erasing didn't finish. Throws `Rejected` when
    /// it is there but can't be read now; asking again tries again.
    public (ManagedSpacePart Part, DeviceRecords Device)? OpenManagedSpace(bool opens, WindowButtonsRule buttons, DateTimeOffset now, IIdSource ids) {
        ArgumentNullException.ThrowIfNull(buttons);
        lock (writing) {
            RequireOpen();
            managedButtons = buttons;
            if (managed is null or { IsGone: true }) managed = ManagedSpaceStore.Open(Directory, opens, buttons, now, ids) ?? managed;
            managedSpace = managed is { IsGone: false } ? managed.Part : null;
            if (managedSpace is not null) EmptyLogsWithin(LaunchLogsDelay);
            return managedSpace is { } part ? (part, managed!.Device) : null;
        }
    }

    /// Starts erasing the managed Space the device keeps, which reads nothing
    /// of it, and answers it as a Space being deleted, or null when there is
    /// none. Throws `Rejected` when even that can't be decided now.
    public ManagedSpacePart? EraseManagedSpace(DateTimeOffset now, IIdSource ids) {
        lock (writing) {
            RequireOpen();
            try {
                if (managed is { IsGone: false }) managed.Erase(ids.Next());
                else if (ManagedSpaceRecord.Read(Directory) is { } record) managed = ManagedSpaceStore.Erasing(Directory, record, now, ids);
            } catch (Exception error) when (error is StorageException or IOException or UnauthorizedAccessException) {
                throw new Rejected(new ManagedSpaceUnreadable());
            }
            return managedSpace = managed is { IsGone: false } ? managed.Part : null;
        }
    }

    /// The session took in the Space `ManagedSpace` answers. From now on, one
    /// that lacks it once its deletion began says that it is erased.
    public void JoinManagedSpace() {
        lock (writing) managed?.Join();
    }

    /// Splits the managed Space off `session` and answers the rest. A Space
    /// that is new gets its store here, one whose deletion began loses its
    /// folder, and one that is gone loses the last word of it. A session that
    /// lacks a Space it was never told to delete leaves the store alone.
    /// Throws `StorageException`. The caller holds the writer lock.
    private SessionState SplitManagedSpace(SessionState session) {
        var part = ManagedSpacePart.Of(session);
        try {
            if (part is null) {
                if (managed is { IsErasing: true, IsGone: false, IsInSession: true }) managed.Finish();
                return session;
            }
            if (part.Deletion is { } deletion) {
                // One that is gone already waits only for the library to say so too.
                if (managed is { IsGone: false }) {
                    managed.Hold(part);
                    managed.Erase(deletion.Id);
                }
            } else {
                if (managed is null or { IsGone: true }) managed = ManagedSpaceStore.Create(Directory, part, managedButtons);
                managed.Hold(part);
            }
        } catch (Exception error) when (error is IOException or UnauthorizedAccessException) {
            throw new StorageException(StorageFailure.Unavailable, "The managed Space's store can't be changed.");
        }
        return ManagedSpacePart.Rest(session);
    }

    /// Writes what the managed Space's store doesn't hold yet, and answers why
    /// it could not, which leaves it for the next save. The caller holds the
    /// writer lock.
    private StorageException? WriteManagedSpace() {
        try {
            if (managed?.Write() == true) EmptyLogsWithin(RemovalLogsDelay);
            return null;
        } catch (StorageException error) {
            return error;
        }
    }

    /// Notes, after a save that waited for the disk, whether the managed
    /// Space's store took its part, since `since` at the latest, and has the
    /// worker try again when it did not. The caller holds the queue lock.
    private void NoteManagedSpace(StorageException? failure, ulong since) {
        managedSince = failure is null ? null : managedSince ?? since;
        if (failure is not null) WriteWithin(Durability.WriteBehind.Delay);
    }

    #endregion
}
