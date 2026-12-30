using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

#region Types

/// What one session intent changes: the next session, how it stages (null
/// for an edit no journal ever reads), what the window that issued it
/// shows next, what it did that the two states cannot tell, the sweep it
/// records, the Quick Window or Peek page it kept or archived, and the clear
/// it made of a Space's open tabs, or of several of them together, which a
/// later intent may take back.
internal sealed record SessionEdit(SessionState Next, SyncStaging? Staging, WindowFollowUp? FollowUp = null,
    SessionTabEvents? Events = null, NativeSessionAuthority.SweepMark? Sweep = null, Guid? Completes = null,
    NativeSessionAuthority.ClearMark? Clears = null);

/// What one session intent's edit reads: the accepted session it edits, the
/// time it is stamped with, where new identities come from, what the device's
/// pages show, and whether an import is only previewed, which reads Spaces
/// this process has not unlocked.
internal sealed record SessionTurn(SessionState Basis, DateTimeOffset Now, IIdSource Ids, Pages? Pages, bool Previewed);

#endregion

public sealed partial class NativeSessionAuthority {
    #region Actions - Intents

    /// Runs one session intent at `now`, drawing new identities from `ids`
    /// and reading what the device's `pages` show, such as the Quick Window
    /// and Peek pages an intent names, and commits what it changed, which the
    /// device publishes. An intent that changes nothing commits nothing, and
    /// publishes only what it did that the session cannot tell, such as the
    /// image a tab now wears, and what its window shows next, such as the tab
    /// it returns to after putting a saved tab's page away. Throws `Rejected`
    /// naming the rule that refused it, or `SaveFailed` when a synchronous
    /// save leaves the session unchanged. For such edits, `beforeSave` can
    /// do retryable work after validation and before the pending state is lost.
    internal void Handle(SessionIntent intent, DateTimeOffset now, IIdSource ids, Pages? pages = null,
        Action<SessionState>? beforeSave = null) {
        ArgumentNullException.ThrowIfNull(intent);
        ArgumentNullException.ThrowIfNull(ids);
        try {
            if (intent.MovedAcross(this, StoredSessionCodec.Stamp(now), commits: true)) return;
        } catch (StorageException error) {
            throw new Rejected(new SaveFailed(error.Reason));
        }
        SessionEdit? edit;
        SessionState previous;
        NativeSessionReplacement? reserved = null;
        // The edit is accepted, or reserved while it is saved, under the lock
        // that computed it, so nothing else can commit in between.
        lock (Gate) {
            edit = Edit(intent, StoredSessionCodec.Stamp(now), ids, pages);
            if (edit is null) return;
            if (edit.Sweep is { } sweep) lastSweep = sweep;
            previous = session;
            if (edit.Next.Equals(previous)) {
                if (edit.Events is null && edit.FollowUp is null) return;
            } else if (edit.Staging is { Urgency.StagesWithSave: true }) {
                beforeSave?.Invoke(previous);
                reserved = Reserve(edit.Next, edit.Completes, edit.FollowUp, edit.Events, edit.Clears);
            } else {
                if (edit.Completes is { } completed) completedTransients.Add(completed);
                if (edit.Clears is { } clear) Remember(clear);
                _ = Accept(edit.Next, Durability.WriteBehind);
            }
        }
        if (reserved is not null) {
            try {
                SaveStaged(reserved, previous, edit.Staging!);
            } catch (StorageException error) {
                throw new Rejected(new SaveFailed(error.Reason));
            }
            return;
        }
        var events = edit.Events ?? SessionTabEvents.None;
        if (edit.Next.Equals(previous)) {
            Published(previous, previous, edit.FollowUp, events);
            return;
        }
        Published(previous, edit.Next, edit.FollowUp, events);
        QueueStage(previous, edit.Next, edit.Staging);
    }

    /// Throws the `Rejected` that would refuse `intent` at `now`, and changes
    /// nothing. New identities come from `ids`, and are never used.
    internal void Check(SessionIntent intent, DateTimeOffset now, IIdSource ids, Pages? pages = null) {
        ArgumentNullException.ThrowIfNull(intent);
        ArgumentNullException.ThrowIfNull(ids);
        if (!intent.MovedAcross(this, StoredSessionCodec.Stamp(now), commits: false)) lock (Gate) _ = Edit(intent, StoredSessionCodec.Stamp(now), ids, pages);
    }

    /// Throws the `Rejected` that would refuse `intent` on `basis` at `now`,
    /// and changes nothing. New identities come from `ids`, and are never used.
    internal void Check(SessionState basis, SessionIntent intent, DateTimeOffset now, IIdSource ids, Pages? pages = null) {
        ArgumentNullException.ThrowIfNull(basis);
        ArgumentNullException.ThrowIfNull(intent);
        ArgumentNullException.ThrowIfNull(ids);
        if (!intent.MovedAcross(this, StoredSessionCodec.Stamp(now), commits: false)) lock (Gate) _ = Edit(basis, intent, StoredSessionCodec.Stamp(now), ids, pages);
    }

    /// The edit an intent makes to the accepted session, validated, or null
    /// for a sweep the last one makes unnecessary. `pages` are what the
    /// device's windows show, which a copy of a tab starts from. An import
    /// `previewed` reads Spaces this process has not unlocked, as a person
    /// sees them before they import. The caller holds the gate.
    private SessionEdit? Edit(SessionIntent intent, DateTimeOffset now, IIdSource ids, Pages? pages, bool previewed = false) =>
        Edit(IntentBasis(), intent, now, ids, pages, previewed);

    /// The edit an intent makes to `basis`, validated, or null for a sweep the
    /// last one makes unnecessary. The caller holds the gate.
    private SessionEdit? Edit(SessionState basis, SessionIntent intent, DateTimeOffset now, IIdSource ids, Pages? pages,
        bool previewed = false) {
        var edit = intent.Edit(this, new SessionTurn(basis, now, ids, pages, previewed));
        if (edit is null) return null;
        var next = Finished(basis, edit.Next, intent.ValidatesWholeSession);
        if (edit.Staging is { } staging) {
            var emptied = next.FoldersGoneSince(edit.Next);
            staging = staging.Deleting(edit.Next.FoldersGoneSince(basis)).Emptying(emptied);
            // A folder the edit empties is marked with the edit's own save, so
            // a crash before a queued stage never leaves its record unmarked,
            // which would bring it back empty on every device.
            if (emptied.Count > 0) staging = staging with { Urgency = SyncUrgency.WithSave };
            edit = edit with { Staging = staging };
        }
        return edit with { Next = next };
    }

    /// `next`, an edit of `basis`, as this session takes it: without the
    /// folders the edit emptied, and validated, whole when `validatesWhole`
    /// and otherwise only where it changed. Throws `Rejected` naming the rule
    /// it breaks. The caller holds the gate.
    private SessionState Finished(SessionState basis, SessionState next, bool validatesWhole = false) {
        var cleared = next.ClearingEmptiedFolders(basis);
        if (validatesWhole) Validate(cleared);
        else Validate(basis, cleared);
        if (ManagedSpacePart.Flaw(basis, cleared) is { } managed) throw new Rejected(managed);
        ValidateBorrowedSession(cleared);
        return cleared;
    }

    /// The accepted session an intent edits. A borrowed Space takes its
    /// owner's current settings, as a refresh would, since an intent proposes
    /// no settings of its own. The caller holds the gate.
    internal SessionState IntentBasis() {
        if (released) throw new Rejected(new UnknownWorkspace(workspaceId));
        if (replacement is not null) throw new Rejected(new WorkspaceBusy(workspaceId));
        if (borrowedSource is not { } source) return session;
        var local = session.Spaces.Single();
        var refreshed = BorrowedSpace(RequireLent(source), local);
        return refreshed == local ? session : session with { Spaces = [refreshed] };
    }

    /// An intent's work on the Space `spaceId` names, asked for in `windowId`.
    internal SpaceEdit Editing(SessionState basis, Guid windowId, Guid spaceId) {
        var space = Editable(basis, spaceId);
        return new(space, Restoring(space), new(IssuingWindow(windowId)));
    }

    /// The Space an intent edits: one `basis` holds that is not being deleted,
    /// and, unless the edit only maintains it, one this process may read. It
    /// is the Space as its sidebar shows it, with the pinned tabs its group
    /// shares, which `SessionState.Replacing` stores back where they belong.
    internal SpaceState Editable(SessionState basis, Guid spaceId, bool maintains = false) {
        var space = basis.KnownSpace(spaceId);
        if (basis.PendingDeletion(spaceId) is not null) throw new Rejected(new SpaceBeingDeleted(spaceId));
        if (!maintains && IsLockedUnderGate(space)) throw new Rejected(new SpaceLocked(spaceId));
        return basis.Viewed(space);
    }

    /// `space` as the device that shows this session draws its sidebar, which
    /// decides the tabs its windows go back to, or as it is stored for a
    /// session no device shows; see `SpaceState.Drawn`.
    internal SpaceState Drawn(SpaceState space) => device?.Drawn(space) ?? space;

    /// The organization of `space` for an edit that may take the tab a window
    /// shows, which then falls back among those the device draws.
    internal BrowserTabCollection Restoring(SpaceState space) => BrowserTabCollection.Restore(space, Drawn(space));

    /// The Space `spaceId` names, as `Editable` reads it, then every other
    /// Space of its group that stays, as it is stored: those an edit of what
    /// the group shares changes.
    internal IReadOnlyList<SpaceState> GroupEditable(SessionState basis, Guid spaceId, bool maintains = false) {
        var space = Editable(basis, spaceId, maintains);
        return [space, .. basis.GroupOf(spaceId)?.Members.Where(member => member.Id != spaceId && basis.PendingDeletion(member.Id) is null)
            .Select(member => Editable(basis, member.Id, maintains)).Select(member => basis.Space(member.Id)!) ?? []];
    }

    /// The Spaces an intent that names none edits: every one `basis` holds that
    /// is not being deleted, and, unless the edit only maintains them, that
    /// this process may read. Each is the Space as it is stored, since a pin
    /// its group shares is the primary's to edit.
    internal IEnumerable<SpaceState> EditableSpaces(SessionState basis, bool maintains = false) =>
        basis.Spaces.Where(space => basis.PendingDeletion(space.Id) is null && (maintains || !IsLockedUnderGate(space)));

    /// The window that issued an intent, as it is now, or null when it is not
    /// open over this workspace.
    internal Window? IssuingWindow(Guid windowId) => device?.Snapshot(workspaceId, windowId);

    /// The tabs the device's other windows over this workspace show in
    /// `spaceId`, or none for a session no device shows.
    internal IReadOnlySet<Guid> TabsShownElsewhere(Guid windowId, Guid spaceId) =>
        device?.TabsShownElsewhere(workspaceId, windowId, spaceId) ?? new HashSet<Guid>();

    /// Whether the window that moves a tab to another Space follows it there,
    /// as the link preferences of the device that shows this session say, or
    /// as they start for a session no device shows.
    internal bool FollowsMovedTabs => device?.FollowsMovedTabs ?? LinkPreferences.Default.FollowsMovedTabs;

    #endregion
}
