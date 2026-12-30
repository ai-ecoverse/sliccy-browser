using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Types

    /// A tab dragged out of the Space `SpaceId` names into the workspace
    /// `Holder`, as that Space's archive takes it, with the place a saved or
    /// pinned one goes back to instead.
    private sealed record LentTab(NativeSessionAuthority Holder, Guid SpaceId, Guid ProfileId, ArchivedTabState Archived, TabHome? Home) {
        #region Actions - Returning

        /// `space`, the Space the tab came from, with the tab back: at its home,
        /// or in the archive for an open tab, one the person deleted, and one
        /// the Space has no room for.
        public SpaceState Returned(SpaceState space) {
            if (Home is null && Archived.Tab.IsStartPage) return space;
            if (Home is null || Archived.Reason.IsExplicitDeletion || space.Tabs.Count >= BrowserTabCollection.MaximumTabs)
                return space with { ArchivedTabs = [.. space.ArchivedTabs, Archived] };
            var edited = BrowserTabCollection.Restore(space);
            edited.InsertTab(BrowserTab.Restore(Archived.Tab), null);
            edited.ReturnTo(Home, Archived.Tab.Id, Archived.ArchivedAt);
            return edited.Capture(space);
        }

        #endregion
    }

    #endregion

    #region Variables

    private readonly NativeSessionAuthority? borrowedSource;
    private readonly Guid borrowedSpace, borrowedProfile;
    private bool released;
    /// The tabs a move took from here to a workspace that borrows a Space, by
    /// identity, in the order they left. Always empty in a session that borrows.
    private readonly OrderedDictionary<Guid, LentTab> lentTabs = [];

    /// The session takes no edits: its workspace closed.
    internal bool IsReleased {
        get {
            lock (Gate) return released;
        }
    }

    #endregion

    #region Constructors

    private NativeSessionAuthority(SessionState initial, NativeSessionAuthority source, Guid space, Guid profile) {
        session = initial; workspaceKind = WorkspaceKind.Borrowed;
        privateBrowsing = source.privateBrowsing; access = source.access;
        borrowedSource = source; borrowedSpace = space; borrowedProfile = profile;
        Index(session);
    }

    #endregion

    #region Actions - Borrowing

    /// A memory-only session that shows the Space `spaceId` names, with its
    /// settings and profile and none of its records, and consults this
    /// session's grants. Throws `Rejected` naming the rule that refuses it; see
    /// `BorrowSpace`.
    internal NativeSessionAuthority Borrow(Guid spaceId, Guid profileId) {
        lock (Gate) {
            if (released) throw new Rejected(new UnknownWorkspace(workspaceId));
            if (!workspaceKind.OwnsSpaces) throw new Rejected(new BorrowedProfileRequiresOwner(workspaceId));
            var original = session.KnownSpace(spaceId);
            if (session.PendingDeletion(spaceId) is not null) throw new Rejected(new SpaceBeingDeleted(spaceId));
            if (original.ProfileId != profileId) throw new Rejected(new SpaceProfileChanged(spaceId));
            if (IsLockedUnderGate(original)) throw new Rejected(new SpaceLocked(spaceId));
            var borrowed = Alone(original) with { Folders = [], Tabs = [], SplitGroups = [], ArchivedTabs = [], History = [] };
            return new(new([borrowed], original.Id, null, [], null) { IsPrivate = session.IsPrivate }, this, spaceId, profileId);
        }
    }

    /// A window torn off from a borrowed Space borrows directly from its owner.
    internal NativeSessionAuthority BorrowForWindow(Guid spaceId, Guid profileId) {
        if (borrowedSource is not { } owner) return Borrow(spaceId, profileId);
        if (borrowedSpace != spaceId || borrowedProfile != profileId) throw new Rejected(new UnknownSpace(spaceId));
        return owner.Borrow(spaceId, profileId);
    }

    /// Whether this session borrows its Space from `owner`.
    internal bool Borrows(NativeSessionAuthority owner) => ReferenceEquals(borrowedSource, owner);

    /// Whether the workspace this session borrows from no longer lends its
    /// Space: it closed, or the Space is gone, uses another profile or is being
    /// deleted. A session that borrows nothing never loses its source, and
    /// one whose source is still saving a merge it published keeps it until
    /// the save ends, since a failed save takes the merge back.
    internal bool LostSource() {
        lock (Gate) return borrowedSource is { } source && source.mergesSaving == 0 && Lent(source) is null;
    }

    /// Brings the borrowed Space's settings up to date with its owner, keeping
    /// its own records and saved-tabs expansion, and answers the state it
    /// replaced and the new one; null when they already match, the source no
    /// longer lends the Space, or a reservation holds the session. The new
    /// state is never saved or staged, since a borrowed session keeps nothing.
    internal (SessionState Previous, SessionState Next)? FollowOwner() {
        lock (Gate) {
            if (released || replacement is not null || borrowedSource is not { } source || Lent(source) is not { } original)
                return null;
            var local = session.Spaces.Single();
            var refreshed = BorrowedSpace(original, local);
            if (refreshed == local) return null;
            var next = session with { Spaces = [refreshed] };
            return (Accept(next, Durability.WriteBehind), next);
        }
    }

    /// Why `source` no longer lends this session its Space, or null while it
    /// does: `UnknownSpace` once it closed, holds no such Space or holds it
    /// with another profile, and `SpaceBeingDeleted` while it deletes it. The
    /// caller holds the gate.
    private Rejection? Withheld(NativeSessionAuthority source) {
        if (source.released || source.session.Space(borrowedSpace)?.ProfileId != borrowedProfile) return new UnknownSpace(borrowedSpace);
        return source.session.PendingDeletion(borrowedSpace) is null ? null : new SpaceBeingDeleted(borrowedSpace);
    }

    /// The Space `source` lends this session, as it holds it now, or null when
    /// it no longer lends it. The caller holds the gate.
    private SpaceState? Lent(NativeSessionAuthority source) => Withheld(source) is null ? source.session.Space(borrowedSpace) : null;

    /// The Space `source` lends this session, as it holds it now, or the
    /// refusal `Withheld` answers. The caller holds the gate.
    private SpaceState RequireLent(NativeSessionAuthority source) =>
        Withheld(source) is { } refusal ? throw new Rejected(refusal) : source.session.KnownSpace(borrowedSpace);

    /// `original` as a session that holds no other Space of its group shows
    /// it: a Sub-Space names no primary there, which the session could not
    /// find, and still browses with its group's profile.
    private static SpaceState Alone(SpaceState original) => original.Membership is { IsSubSpace: true } joined
        ? original with { Membership = SpaceMembership.Leading(original.ProfileId, joined.ModifiedAt) } : original;

    /// The borrowed Space with its owner's current settings and its own
    /// organization. Organization belongs to the temporary workspace: its
    /// records, its split metadata and whether its saved tabs are expanded.
    /// Every other setting follows its owner.
    private static SpaceState BorrowedSpace(SpaceState original, SpaceState local) => Alone(original) with {
        Folders = local.Folders,
        Tabs = local.Tabs,
        SplitGroups = local.SplitGroups,
        ArchivedTabs = local.ArchivedTabs,
        History = local.History,
        Settings = original.Settings with {
            IsSavedTabsExpanded = local.Settings.IsSavedTabsExpanded,
            SavedTabsExpansionModifiedAt = local.Settings.SavedTabsExpansionModifiedAt
        }
    };

    /// Refuses `value`, a state of a borrowed session, unless it shows only
    /// its Space with the settings its owner holds now: `UnknownSpace` once
    /// the owner no longer lends the Space, `SpaceBeingDeleted` while the
    /// owner deletes it, and `BorrowedProfileRequiresOwner` for a change only
    /// the owner may make. A temporary workspace borrows one existing profile;
    /// it never replaces it. Any other session always passes.
    private void ValidateBorrowedSession(SessionState value) {
        if (borrowedSource is not { } source) return;
        if (!ShowsCurrent(RequireLent(source), value)) throw new Rejected(new BorrowedProfileRequiresOwner(workspaceId));
    }

    /// Whether `value`, a state of a borrowed session, shows only its Space
    /// with the settings `original`, the Space its owner lends, holds now.
    private static bool ShowsCurrent(SpaceState original, SessionState value) =>
        value.Spaces.Count == 1 && BorrowedSpace(original, value.Spaces[0]) == value.Spaces[0];

    /// Whether the session takes an edit it did not ask for, such as a page's
    /// report or a window showing a tab: its workspace is open, no
    /// reservation holds it, and a borrowed session's owner still lends its
    /// Space with the settings it shows; the core brings a borrowed session
    /// up to date as soon as its owner changes. The caller holds the gate.
    private bool TakesEdits() => !released && replacement is null
        && (borrowedSource is not { } source || Lent(source) is { } original && ShowsCurrent(original, session));

    /// Gives the owner's Space back the tabs that came from it and never went
    /// back, as this workspace is about to close: a saved or pinned one to its
    /// place there, and any other to the archive, each open one as closed at
    /// `now`, and each the person already closed here as it was archived.
    /// Tabs first opened here go with the workspace, as does everything once
    /// the owner no longer lends its Space.
    internal void ReturnVisitingTabs(DateTimeOffset now) {
        if (borrowedSource is not { } owner) return;
        LentTab[] returning;
        lock (Gate) {
            if (released) return;
            var visiting = owner.lentTabs.Where(lent => ReferenceEquals(lent.Value.Holder, this)).ToArray();
            if (visiting.Length == 0) return;
            returning = [.. visiting.Select(lent => Leaving(lent.Key, lent.Value, StoredSessionCodec.Stamp(now))).OfType<LentTab>()];
            foreach (var (tabId, _) in visiting) owner.lentTabs.Remove(tabId);
        }
        if (returning.Length > 0) owner.TakeBack(returning, borrowedSpace, borrowedProfile);
    }

    /// Takes `returning`, tabs a workspace that borrows the Space `spaceId`
    /// names held, back into that Space, saved behind and staged soon. A
    /// Space that is gone, uses another profile or is being deleted takes none.
    private void TakeBack(IReadOnlyList<LentTab> returning, Guid spaceId, Guid profileId) {
        SessionState previous, next;
        lock (Gate) {
            if (!TakesEdits() || session.PendingDeletion(spaceId) is not null
                || session.Space(spaceId) is not { } space || space.ProfileId != profileId) return;
            var held = session.Spaces.SelectMany(kept => kept.Tabs.Select(tab => tab.Id)
                .Concat(kept.ArchivedTabs.Select(archived => archived.Tab.Id))).ToHashSet();
            var taken = returning.Where(lent => !held.Contains(lent.Archived.Tab.Id)).Reverse()
                .Aggregate(space, (taking, lent) => lent.Returned(taking));
            if (taken == space) return;
            next = Finished(session, session.Replacing(taken));
            previous = Accept(next, Durability.WriteBehind);
        }
        Published(previous, next, followUp: null, SessionTabEvents.None);
        QueueStage(previous, next, SyncStaging.Creation);
    }

    /// `lent`, the tab `tabId` names, as its owner takes it back, closed at
    /// `at` unless the person closed it here before, or null once it is gone
    /// from here. It is in no folder or split here, since those stay behind. A
    /// saved or pinned one the person closed opens next where its owner's
    /// settings say. The caller holds the gate.
    private LentTab? Leaving(Guid tabId, LentTab lent, DateTimeOffset at) {
        var local = session.Spaces.Single();
        if (local.ArchivedTabs.FirstOrDefault(closed => closed.Tab.Id == tabId) is { } archived) {
            var closed = lent.Home is { } home && borrowedSource is { } owner
                && owner.ClosePolicy(owner.session, home.Tab.Placement) == SavedTabClosePolicy.ReturnToSavedUrl
                ? home.PutAway(archived.Tab) : archived.Tab;
            return lent with { Archived = archived with { Tab = Unplaced(closed) } };
        }
        return local.Tabs.FirstOrDefault(open => open.Id == tabId) is { } tab
            ? lent with { Archived = new(Unplaced(tab), at, ArchiveReason.Closed) } : null;
    }

    private static TabState Unplaced(TabState tab) =>
        tab.SavedAt(null) with { Placement = TabPlacement.Current, FolderId = null, SplitGroupId = null };

    /// Tells the owner what became of the tabs it lent here, so its file holds
    /// them as they are now. The caller holds the gate.
    private void ReportVisitingTabs() {
        if (borrowedSource is not { lentTabs.Count: > 0 } owner || released) return;
        bool changed = false;
        foreach (var (tabId, lent) in owner.lentTabs.Where(lent => ReferenceEquals(lent.Value.Holder, this)).ToArray()) {
            if (Leaving(tabId, lent, lent.Archived.ArchivedAt) is not { } leaving) changed |= owner.lentTabs.Remove(tabId);
            else if (leaving != lent) {
                owner.lentTabs[tabId] = leaving;
                changed = true;
            }
        }
        if (changed && owner is { replacement: null, mergesSaving: 0, released: false }) _ = owner.Accept(owner.session, Durability.Deferred);
    }

    /// `state` as the file keeps it: with the tabs lent to a workspace that
    /// keeps nothing back in their Space, where the next launch finds them if
    /// Crest ends before that workspace closes. The caller holds the gate.
    private SessionState Filed(SessionState state) {
        foreach (var lent in lentTabs.Values.Reverse()) {
            var tabId = lent.Archived.Tab.Id;
            if (state.PendingDeletion(lent.SpaceId) is not null
                || state.Space(lent.SpaceId) is not { } space || space.ProfileId != lent.ProfileId
                || state.Spaces.Any(kept => kept.Tabs.Any(tab => tab.Id == tabId)
                    || kept.ArchivedTabs.Any(archived => archived.Tab.Id == tabId))) continue;
            state = state.Replacing(lent.Returned(space));
        }
        return state;
    }

    /// Takes no more edits. The core then drops the workspace's pages and
    /// windows and publishes that it closed.
    internal void Close() {
        lock (Gate) released = true;
    }

    #endregion
}
