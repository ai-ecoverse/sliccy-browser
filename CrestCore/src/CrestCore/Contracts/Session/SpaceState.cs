using System.Collections.ObjectModel;

using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// A Space: its <see cref="Settings"/>, its tabs, folders and split metadata, and the
/// history and archive it keeps. Every Space has a profile of its own,
/// <see cref="OwnProfileId"/>, which never changes and no other Space has. A Space
/// browses with <see cref="ProfileId"/>: its own, unless its
/// <see cref="Membership"/> makes it a Sub-Space of another Space's session, while its
/// own profile waits unused. <see cref="Membership"/> is null for a Space that never
/// joined a group. A Space that <see cref="IsManaged"/> holds an organization's data for
/// the account the device's management enrolled: it stays on this device, never syncs,
/// never joins a group, and nothing it holds moves to another Space or comes from one.
public sealed record SpaceState(
    Guid Id,
    Guid OwnProfileId,
    SpaceSettings Settings,
    IReadOnlyList<FolderState> Folders,
    IReadOnlyList<TabState> Tabs,
    IReadOnlyList<SplitGroupState> SplitGroups,
    IReadOnlyList<ArchivedTabState> ArchivedTabs,
    IReadOnlyList<HistoryEntryState> History,
    SpaceMembership? Membership = null,
    bool IsManaged = false) {
    #region Types

    /// An outline with the lists it was resolved from.
    private sealed class ResolvedSidebar(IReadOnlyList<TabState> tabs, IReadOnlyList<FolderState> folders, SidebarOutline outline) {
        public SidebarOutline? Outline(IReadOnlyList<TabState> currentTabs, IReadOnlyList<FolderState> currentFolders) =>
            ReferenceEquals(tabs, currentTabs) && ReferenceEquals(folders, currentFolders) ? outline : null;
    }

    /// An immutable array-backed list owned by `SpaceState`, so copying a Space
    /// or deriving a history list keeps the same identity without re-copying.
    private sealed class OwnedList<T>(T[] items) : ReadOnlyCollection<T>(items);

    #endregion

    #region Variables

    /// Collections are owned when constructed or replaced on a copy.
    public IReadOnlyList<FolderState> Folders {
        get;
        init => field = Own(value);
    } = Own(Folders);

    public IReadOnlyList<TabState> Tabs {
        get;
        init => field = Own(value);
    } = Own(Tabs);

    public IReadOnlyList<SplitGroupState> SplitGroups {
        get;
        init => field = Own(value);
    } = Own(SplitGroups);

    public IReadOnlyList<ArchivedTabState> ArchivedTabs {
        get;
        init => field = Own(value);
    } = Own(ArchivedTabs);

    public IReadOnlyList<HistoryEntryState> History {
        get;
        init => field = Own(value);
    } = Own(History);

    /// The profile the Space browses with: the session it shares as a
    /// Sub-Space, or took over as a primary, otherwise its own.
    [Resolved]
    public Guid ProfileId => Membership?.SharedProfileId ?? OwnProfileId;

    /// The Space whose pinned tabs the Space's sidebar shows in place of its
    /// own, which it keeps hidden meanwhile: its primary, while it is a Sub-Space whose
    /// group shares pinned tabs; null while it shows its own.
    [Resolved]
    public Guid? PinOwnerId => Membership?.PrimaryId is { } primary && !Settings.SeparatesPinnedTabs ? primary : null;

    /// The primary whose session the Space joined, or null for a primary or a
    /// Space on its own.
    internal Guid? PrimaryId => Membership?.PrimaryId;

    /// For the Space as its sidebar shows it, the Space whose pinned tabs it
    /// holds in place of its own; null for the Space as it is stored. See
    /// `SessionState.Viewed`.
    internal Guid? ViewsPinsOf { get; init; }

    /// The archived tabs, the one that arrived last first, which is the order
    /// a person reopens them in.
    internal IEnumerable<ArchivedTabState> RecentlyClosed => ArchivedTabs.OrderByDescending(archived => archived.ArchivedAt);

    /// When a tab of the Space was last shown, or the earliest time when it
    /// holds none.
    internal DateTimeOffset LastShownAt => Tabs.Count == 0 ? DateTimeOffset.MinValue : Tabs.Max(tab => tab.LastActivatedAt);

    /// What the Space's sidebar lists, resolved from its tabs and folders. It is
    /// resolved once for the lists it reads; a copy made with <c>with</c> keeps it only
    /// while it holds the same tab and folder lists.
    [Resolved]
    public SidebarOutline Sidebar {
        get {
            if (sidebar?.Outline(Tabs, Folders) is { } outline) return outline;
            var resolved = SidebarOutline.Of(Tabs, Folders);
            sidebar = new ResolvedSidebar(Tabs, Folders, resolved);
            return resolved;
        }
    }

    private ResolvedSidebar? sidebar;

    /// How the Space's folders hold one another.
    internal FolderTree FolderTree => new(Folders);

    /// The complete sidebar and tabs a Sub-Space shows when it shares its
    /// primary's pins. Sent with read-model snapshots, never stored.
    [Resolved]
    public SharedPinSidebar? SharedPins => PublishedSharedPins;

    internal SharedPinSidebar? PublishedSharedPins { get; init; }

    /// Whether this process may not show the Space: it, or another Space of
    /// its group, asks for authentication and holds no grant here. A Space no
    /// workspace published is locked while it asks for authentication. Sent
    /// with read-model snapshots, never stored.
    [Resolved]
    public bool IsLocked => PublishedAvailability?.IsLocked ?? Settings.RequiresAuthentication;

    /// Whether this device is deleting the Space. Sent with read-model
    /// snapshots, never stored.
    [Resolved]
    public bool IsDeleting => PublishedAvailability?.IsDeleting == true;

    internal SpaceAvailability? PublishedAvailability { get; init; }

    #endregion

    #region Actions - Sidebar

    /// Whether the Space's sidebar shows the section's rows: a section a person
    /// may collapse shows them while the Space keeps its saved tabs expanded.
    public bool Shows(TabPlacement section) {
        ArgumentNullException.ThrowIfNull(section);
        return !section.IsCollapsible || Settings.IsSavedTabsExpanded;
    }

    /// The Space as `layout` draws its sidebar: with its saved tabs open where
    /// no title there folds them away. It is read to choose what a window
    /// shows, and never stored.
    internal SpaceState Drawn(DeviceLayout layout) => Settings.IsSavedTabsExpanded || layout.ShowsSpaceTitle
        ? this : this with { Settings = Settings with { IsSavedTabsExpanded = true } };

    /// The rows a person steps through in the Space's sidebar, in order; see
    /// <see cref="SidebarOutline.Stops"/>.
    internal SidebarStops Stops() => Sidebar.Stops(Folders, Shows);

    /// As `Stops`, with the rows a window's sidebar keeps under a closed
    /// folder: those that show a tab `kept` answers for it.
    internal SidebarStops Stops(Func<FolderState, IReadOnlySet<Guid>> kept) => Sidebar.Stops(Folders, Shows, kept);

    /// The tab the Space shows when its selection is gone or no window chose one:
    /// the first open tab, else the first pinned one, else the first saved one, among those
    /// its sidebar shows and its Start Pages; see <see cref="SidebarOutline.FallbackTab"/>.
    public Guid? FallbackTab() => Sidebar.FallbackTab(Tabs, Folders, Shows);

    /// Whether each tab shows the kind of content it shows in `other`, this
    /// Space before or after an edit: a page, a native view or a Start Page.
    internal bool HoldsPagesOf(SpaceState other) => ReferenceEquals(Tabs, other.Tabs)
        || Tabs.Select(tab => (tab.Id, tab.Surface)).SequenceEqual(other.Tabs.Select(tab => (tab.Id, tab.Surface)));

    /// The Space as a menu row draws it: its crest, from its symbol and look.
    internal MenuIcon MenuIcon => new SpaceCrestMenuIcon(Settings.Symbol, Settings.Look);

    /// The tab "Split With Next Tab" would add to the split of the shown tab
    /// <paramref name="shownTabId"/>: the first tab row after the row that holds it, in
    /// the same list of the sidebar, whose tab is in no split; or null. A Start Page,
    /// which the sidebar lists nowhere, has none.
    public Guid? SplitCandidate(Guid shownTabId) {
        foreach (var list in Sidebar.Lists) {
            int shown = -1;
            for (int index = 0; index < list.Rows.Count && shown < 0; index++)
                if (!list.Rows[index].Kind.OpensList && list.Rows[index].Members.Contains(shownTabId)) shown = index;
            if (shown < 0) continue;
            var grouped = Tabs.Where(tab => tab.SplitGroupId is not null).Select(tab => tab.Id).ToHashSet();
            return list.Rows.Skip(shown + 1).FirstOrDefault(row => row.Kind == SidebarRowKind.Tab && !grouped.Contains(row.Id))?.Id;
        }
        return null;
    }

    /// The split row the sidebar draws holding `tabId`, or null when it draws
    /// the tab in no split.
    internal SidebarRow? SplitRowContaining(Guid tabId) =>
        Sidebar.Lists.SelectMany(list => list.Rows).FirstOrDefault(row => row.Kind.GroupsTabs && row.Members.Contains(tabId));

    /// The members of the split row the sidebar draws for the split `groupId`,
    /// in order, or none when it draws no such row.
    internal IReadOnlyList<Guid> SplitMembers(Guid groupId) =>
        Sidebar.Lists.SelectMany(list => list.Rows).FirstOrDefault(row => row.Kind.GroupsTabs && row.Id == groupId)?.Members ?? [];

    /// Every folder of `sections`, in the order the sidebar lists them, each
    /// with its place among the folders around it, "Parent › Child", as the
    /// Mac's `SpaceModel.folderChoices(in:)` names them.
    internal IReadOnlyList<(FolderState Folder, string PathTitle)> FolderChoices(params TabPlacement[] sections) {
        var tree = FolderTree;
        return [.. sections.SelectMany(Sidebar.EveryRow).Where(row => row.Kind.OpensList)
            .Select(row => (tree.Folder(row.Id), tree.PathTitle(row.Id)))];
    }

    /// Where a tab taken out of `folderId` goes at the top level of the open
    /// tabs: just after the outermost folder around it, before the row that
    /// follows that folder, as the Mac's `SidebarListModel.placement(after:)`
    /// places it.
    internal (Guid? BeforeTabId, Guid? BeforeFolderId) SlotAfterOutermostFolder(Guid folderId) {
        var outermost = FolderTree.Outermost(folderId);
        var next = Sidebar.EveryRow(TabPlacement.Current).Where(row => row.ParentFolderId is null)
            .SkipWhile(row => row.Id != outermost.Id).Skip(1).FirstOrDefault();
        return next is null ? (null, null) : next.Kind.OpensList ? (null, next.Id) : (next.Members[0], null);
    }

    /// Every tab `folderId` holds, however deep, in the order the sidebar
    /// lists them.
    internal IReadOnlyList<Guid> TabIdsInFolder(Guid folderId) {
        var tree = FolderTree;
        var inside = tree.Subtree(folderId);
        return [.. Sidebar.EveryRow(tree.Folder(folderId).Location)
            .Where(row => row.ParentFolderId is { } parent && inside.Contains(parent)).SelectMany(row => row.Members)];
    }

    #endregion

    #region Actions - Loading

    /// The tabs a window shows without loading a page: those among
    /// <paramref name="loaded"/>, whose page is loaded, and those with no page to load, a
    /// Start Page or a native view. With no <paramref name="loaded"/> tabs known, only
    /// those with no page to load.
    internal IReadOnlySet<Guid> ShownWithoutLoading(IReadOnlySet<Guid>? loaded) =>
        Tabs.Where(tab => !tab.Surface.ShowsPage || loaded?.Contains(tab.Id) == true).Select(tab => tab.Id).ToHashSet();

    #endregion

    #region Actions - Imports

    /// The name and look the Space has, as a review or a setup offers them.
    internal SpaceCustomization Customization => new(Settings.Name, Settings.Symbol, Settings.Accent, Settings.Look);

    /// The first of `destinations` not in `joined` whose name matches this
    /// Space's. Two Space names match on letters and digits only, ignoring
    /// case, accents and width; a name with neither never matches.
    internal SpaceState? Joining(IReadOnlyList<SpaceState> destinations, IReadOnlySet<Guid> joined) {
        string key = FolderState.MatchKey(Settings.Name);
        return key.Length == 0 ? null
            : destinations.FirstOrDefault(existing => !joined.Contains(existing.Id) && FolderState.MatchKey(existing.Settings.Name) == key);
    }

    /// This Space's tabs at an address `other` holds a tab at.
    internal Guid[] TabsAlsoIn(SpaceState other) {
        var keys = other.TabKeys();
        return [.. Tabs.Where(tab => tab.Url is not null && keys.Contains(UrlKey(tab.Url))).Select(tab => tab.Id)];
    }

    private HashSet<string> TabKeys() =>
        Tabs.Where(tab => tab.Url is not null).Select(tab => UrlKey(tab.Url!)).ToHashSet(StringComparer.Ordinal);

    /// The key two tab addresses match on: the address a history visit would
    /// record, or the address itself when history would not record it.
    private static string UrlKey(string url) => new WebAddress(url).Normalized ?? url;

    #endregion

    #region Actions - Settings

    /// The Space with `settings`, or itself when it already has them, so an
    /// edit that changes nothing publishes nothing.
    internal SpaceState Configured(SpaceSettings settings) => settings == Settings ? this : this with { Settings = settings };

    /// What removing this Space's lock asks the device owner and sends once
    /// authenticated, matching `BrowserSpaceAccessController.updatePolicy`.
    internal BeginSpaceLockRemoval LockRemoval(Guid workspaceId) => new(
        Id,
        SpaceQuestionLabel.UnlockReason.WithName(Settings.Name),
        SpaceQuestionLabel.LockChangeFailed.WithName(Settings.Name),
        SpaceQuestionLabel.SpaceRelocked.WithName(Settings.Name),
        new SetSpaceAccess(workspaceId, Id, SpaceAccessPolicy.Open));

    #endregion

    #region Actions - History and archive

    /// The Space without the history entries `removes` picks, or itself when
    /// it picks none.
    internal SpaceState WithoutHistory(Func<HistoryEntryState, bool> removes) => WithoutHistory((entry, _) => removes(entry));

    /// The Space without the history entries `removes` picks by entry and
    /// position, or itself when it picks none.
    internal SpaceState WithoutHistory(Func<HistoryEntryState, int, bool> removes) {
        IReadOnlyList<HistoryEntryState> kept = [.. History.Where((entry, index) => !removes(entry, index))];
        return kept.Count == History.Count ? this : this with { History = kept };
    }

    /// The Space without the history and archive entries older at `now` than
    /// it keeps them, or itself when none are.
    internal SpaceState Retained(DateTimeOffset now) {
        var retention = Settings.BrowsingPreferences.DataRetention;
        var seconds = StoredSessionCodec.Seconds(now);
        var space = this;
        if (retention.History.Lifetime is { } history) {
            var expired = DataRetention.Expired(Seconds(History.Select(entry => entry.LastVisitedAt)), seconds,
                history.TotalSeconds).ToHashSet();
            space = space.WithoutHistory((_, index) => expired.Contains(index));
        }
        if (retention.Archive.Lifetime is { } archive) {
            var expired = DataRetention.Expired(Seconds(ArchivedTabs.Select(archived => archived.ArchivedAt)), seconds,
                archive.TotalSeconds).ToHashSet();
            if (expired.Count > 0) space = space with { ArchivedTabs = [.. ArchivedTabs.Where((_, index) => !expired.Contains(index))] };
        }
        return space;
    }

    /// The Space with its open tabs unused at `now` for longer than its
    /// cleanup lifetime archived, keeping `kept`, or itself when none are.
    internal SpaceState CleanedUp(DateTimeOffset now, IReadOnlySet<Guid>? kept) {
        if (Settings.BrowsingPreferences.CurrentTabCleanup.Lifetime is not { } lifetime) return this;
        var edited = BrowserTabCollection.Restore(this);
        edited.CleanupCurrentTabs(null, lifetime, now, kept?.ToArray());
        return Tabs.SequenceEqual(edited.TabStates) ? this : edited.Capture(this);
    }

    /// The dates as the stored format's seconds, which the removal policies read.
    private static double[] Seconds(IEnumerable<DateTimeOffset> dates) => dates.Select(StoredSessionCodec.Seconds).ToArray();

    #endregion

    #region Actions - Rebasing

    /// This Space, or `held` when the two are equal; otherwise this Space
    /// with each list, and each item, that equals the one `held` holds
    /// replaced by it, so what stayed the same stays the same object.
    internal SpaceState Reusing(SpaceState held) {
        if (Equals(held)) return held;
        return this with {
            Settings = Settings == held.Settings ? held.Settings : Settings,
            Folders = Reused(Folders, held.Folders, folder => folder.Id),
            Tabs = Reused(Tabs, held.Tabs, tab => tab.Id),
            SplitGroups = Reused(SplitGroups, held.SplitGroups, split => split.Id),
            ArchivedTabs = Reused(ArchivedTabs, held.ArchivedTabs, archived => archived.Tab.Id),
            History = Reused(History, held.History, entry => entry.Id)
        };
    }

    /// `items`, or `held` when the two are equal; otherwise `items` with each
    /// item that equals the one of its identity `held` holds replaced by it.
    private static IReadOnlyList<T> Reused<T>(IReadOnlyList<T> items, IReadOnlyList<T> held, Func<T, Guid> identity) where T : notnull {
        if (ReferenceEquals(items, held) || items.SequenceEqual(held)) return held;
        var before = new Dictionary<Guid, T>(held.Count);
        foreach (var item in held) before.TryAdd(identity(item), item);
        return [.. items.Select(item => before.TryGetValue(identity(item), out var old) && EqualityComparer<T>.Default.Equals(item, old) ? old : item)];
    }

    /// This Space, which a merge made from `basis`, with the edits that turned
    /// `basis` into `edited` while the merge computed; see `SyncRebase` and
    /// `SyncListRebase`. Null when they cannot be carried.
    internal SpaceState? Rebased(SpaceState basis, SpaceState edited) {
        if (Equals(basis)) return edited;
        if (Id != edited.Id
            || !new SyncRebase<Guid>(OwnProfileId, basis.OwnProfileId, edited.OwnProfileId).TryCarry(out var ownProfile)
            || !new SyncRebase<SpaceMembership?>(Membership, basis.Membership, edited.Membership).TryCarry(out var membership)
            || !new SyncRebase<SpaceSettings>(Settings, basis.Settings, edited.Settings).TryCarry(out var settings)
            || new SyncListRebase<FolderState>(Folders, basis.Folders, edited.Folders, folder => folder.Id).Carried() is not { } folders
            || new SyncListRebase<TabState>(Tabs, basis.Tabs, edited.Tabs, tab => tab.Id).Carried() is not { } tabs
            || new SyncListRebase<SplitGroupState>(SplitGroups, basis.SplitGroups, edited.SplitGroups, split => split.Id).Carried() is not { } splits
            || new SyncListRebase<ArchivedTabState>(ArchivedTabs, basis.ArchivedTabs, edited.ArchivedTabs, archived => archived.Tab.Id)
                .Carried() is not { } archived
            || new SyncListRebase<HistoryEntryState>(History, basis.History, edited.History, entry => entry.Id).Carried() is not { } history)
            return null;
        return this with {
            OwnProfileId = ownProfile,
            Membership = membership,
            Settings = settings,
            Folders = folders,
            Tabs = tabs,
            SplitGroups = splits,
            ArchivedTabs = archived,
            History = NewestFirst(history)
        };
    }

    /// The identities of the items this Space holds in a list where `basis`
    /// did not hold them: the tabs, live or archived, folders, splits and
    /// visits an edit added there or moved there from another list.
    internal IEnumerable<Guid> PlacedSince(SpaceState basis) =>
        Placed(Tabs, basis.Tabs, tab => tab.Id)
            .Concat(Placed(ArchivedTabs, basis.ArchivedTabs, archived => archived.Tab.Id))
            .Concat(Placed(Folders, basis.Folders, folder => folder.Id))
            .Concat(Placed(SplitGroups, basis.SplitGroups, split => split.Id))
            .Concat(Placed(History, basis.History, entry => entry.Id));

    /// The identities of every item this Space holds: its tabs, live or
    /// archived, folders, splits and visits.
    internal IEnumerable<Guid> ItemIds() =>
        Tabs.Select(tab => tab.Id)
            .Concat(ArchivedTabs.Select(archived => archived.Tab.Id))
            .Concat(Folders.Select(folder => folder.Id))
            .Concat(SplitGroups.Select(split => split.Id))
            .Concat(History.Select(entry => entry.Id));

    /// The identities of the items of `items` that `held` does not hold.
    private static IEnumerable<Guid> Placed<T>(IReadOnlyList<T> items, IReadOnlyList<T> held, Func<T, Guid> identity) {
        if (ReferenceEquals(items, held)) return [];
        var before = held.Select(identity).ToHashSet();
        return items.Select(identity).Where(id => !before.Contains(id));
    }

    /// `history`, newest first, as a merge leaves it: a visit the edits
    /// carried keeps its entry where the merge held it, which may be below an
    /// entry the merge brought that is older than the visit.
    private static IReadOnlyList<HistoryEntryState> NewestFirst(IReadOnlyList<HistoryEntryState> history) {
        for (int index = 1; index < history.Count; index++) {
            if (history[index].LastVisitedAt > history[index - 1].LastVisitedAt)
                return [.. history.OrderByDescending(entry => entry.LastVisitedAt)];
        }
        return history;
    }

    #endregion

    #region Actions - Equality

    /// Returns `value` as an immutable list owned by `SpaceState`, reusing it
    /// directly when it is already owned.
    internal static IReadOnlyList<T> Own<T>(IReadOnlyList<T> value) =>
        value is OwnedList<T> owned ? owned : new OwnedList<T>([.. value]);

    /// Adopts a freshly allocated array that nothing else holds into an
    /// immutable list owned by `SpaceState`.
    internal static IReadOnlyList<T> Adopt<T>(T[] ownedItems) => new OwnedList<T>(ownedItems);

    public bool Equals(SpaceState? other) => ReferenceEquals(this, other) || other is not null
        && Id == other.Id
        && OwnProfileId == other.OwnProfileId
        && Membership == other.Membership
        && Settings == other.Settings
        && (ReferenceEquals(Folders, other.Folders) || Folders.SequenceEqual(other.Folders))
        && (ReferenceEquals(Tabs, other.Tabs) || Tabs.SequenceEqual(other.Tabs))
        && (ReferenceEquals(SplitGroups, other.SplitGroups) || SplitGroups.SequenceEqual(other.SplitGroups))
        && (ReferenceEquals(ArchivedTabs, other.ArchivedTabs) || ArchivedTabs.SequenceEqual(other.ArchivedTabs))
        && (ReferenceEquals(History, other.History) || History.SequenceEqual(other.History));

    public override int GetHashCode() => HashCode.Combine(Id, OwnProfileId, Settings.Name, Tabs.Count, Settings.AccessPolicy);

    #endregion
}
