using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Shared records become a typed session. Where a Space keeps its passwords,
/// native pages and image choices come only from this device; encoding stays
/// at the journal boundary.
public static class NativeSyncMaterializer {
    #region Actions - Materialization

    internal static SessionState Materialize(SessionState session, SyncPreferences policy, IReadOnlyList<SyncSessionRecord> records,
        DateTimeOffset now, SpaceAccessAuthority? access, IIdSource? closureIds = null, IReadOnlySet<Guid>? away = null) {
        var owners = records.Where(record => record.Kind == SyncRecordKind.Folder).ToDictionary(record => record.Id, record => record.SpaceId);
        var emptied = records.Where(record => record.Payload is FolderPayload { IsEmptied: true }).Select(record => record.Id).ToHashSet();
        var deletedAt = records.Where(record => record.Kind == SyncRecordKind.Folder && record.Tombstone is not null)
            .ToDictionary(record => record.Id, record => record.Tombstone!.DeletedAt.Moment);
        var deleted = deletedAt.Keys.ToHashSet();
        var locals = session.Spaces.ToDictionary(space => space.Id);
        var pending = session.DeletingSpaceIds;
        var brandingIds = records.Where(record => record.Kind == SyncRecordKind.Space && record.SuppliesBranding).Select(record => record.Id).ToHashSet();
        var bySpace = records.ToLookup(record => record.SpaceId);
        var spaces = new List<SpaceState>();
        var profiles = new HashSet<Guid>();
        foreach (var remote in Payloads<SpacePayload>(records).OrderBy(space => space.OrderToken, StringComparer.Ordinal)
            .ThenBy(space => space.Id.ToString("D"), StringComparer.Ordinal)) {
            if (!profiles.Add(remote.ProfileId)) throw Error(SyncRecordFlaw.SharedProfile, remote.ProfileId);
            locals.TryGetValue(remote.Id, out var local);
            if (local is not null && local.OwnProfileId != remote.ProfileId) throw Error(SyncRecordFlaw.ProfileChanged, remote.Id);
            if (pending.Contains(remote.Id) && local is not null) { spaces.Add(local); continue; }
            var own = bySpace[remote.Id].ToArray();
            var folders = Folders(remote.Id, own, policy, local, owners, deleted, emptied);
            var tabs = Tabs(remote.Id, own, policy, local, folders, owners, deletedAt, away);
            folders = Shown(folders, new FolderTree(folders).Holding(tabs), emptied);
            var archive = Archive(own, policy, local, tabs, closureIds);
            var history = History(own, policy, local);
            var localSplitIds = (local?.Tabs ?? []).Where(tab => !Portable(tab) && tab.SplitGroupId is not null)
                .Select(tab => tab.SplitGroupId!.Value).ToHashSet();
            var groups = remote.SplitGroups is { } supplied ? supplied.Select(Group).ToList() : (local?.SplitGroups ?? []).ToList();
            var groupIds = groups.Select(group => group.Id).ToHashSet();
            groups.AddRange((local?.SplitGroups ?? []).Where(group => localSplitIds.Contains(group.Id) && !groupIds.Contains(group.Id)));
            if (tabs.Count == 0) tabs.Add(new(Guid.NewGuid(), TabKind.StartPage.Name, null, null, null, TabKind.StartPage.Symbol,
                null, null, null, TabPlacement.Current, null, null, now, null, null, null, false));
            var (credentials, credentialsModifiedAt) = CredentialPreferences(local, remote);
            var (accessPolicy, accessModifiedAt) = AccessPolicy(local, remote, access);
            var (separatesPins, separatesPinsModifiedAt) = remote is { SeparatesPinnedTabsModifiedAt: { } pinsChosenAt }
                ? (remote.SeparatesPinnedTabs ?? false, pinsChosenAt.Moment)
                : (local?.Settings.SeparatesPinnedTabs ?? false, local?.Settings.SeparatesPinnedTabsModifiedAt);
            var settings = new SpaceSettings(remote.Name, remote.Symbol, remote.Accent, brandingIds.Contains(remote.Id) ? remote.Branding : null, remote.BrowsingPreferences,
                credentials, accessPolicy, remote.IsSavedTabsExpanded, remote.SavedTabsExpansionModifiedAt?.Moment,
                credentialsModifiedAt, accessModifiedAt, separatesPins, separatesPinsModifiedAt, ProtectionModifiedAt(local, remote, now));
            spaces.Add(new(remote.Id, remote.ProfileId, settings, folders, tabs, groups, archive, history, Membership(local, remote)));
        }
        foreach (var id in pending.Where(id => spaces.All(space => space.Id != id))) {
            var local = locals[id];
            if (!profiles.Add(local.OwnProfileId)) throw Error(SyncRecordFlaw.SharedProfile, local.OwnProfileId);
            spaces.Add(local);
        }
        if (spaces.Count == 0) return session;
        // The managed account's Space never syncs, so it stays where this device keeps it.
        foreach (var (local, index) in session.Spaces.Select((space, index) => (space, index))
                     .Where(entry => entry.space.IsManaged && spaces.All(space => space.Id != entry.space.Id))) {
            if (!profiles.Add(local.OwnProfileId)) throw Error(SyncRecordFlaw.SharedProfile, local.OwnProfileId);
            spaces.Insert(Math.Min(index, spaces.Count), local);
        }
        return session with { Spaces = spaces, DisposableSeedMarker = null };
    }

    private static IEnumerable<T> Payloads<T>(IReadOnlyList<SyncSessionRecord> records) where T : SyncPayload =>
        records.Select(record => record.Payload).OfType<T>();

    private static bool Portable(TabState tab) => SyncedAddress.IncludesTab(tab.Url, tab.NativeContent is not null, tab.SavedUrl);

    private static bool Portable(TabPayload tab) =>
        SyncedAddress.IncludesTab(tab.Url?.Text, tab.NativeContent is not null, tab.SavedUrl?.Text);

    private static Dictionary<Guid, FolderState> LocalFolders(SpaceState? local) => (local?.Folders ?? []).ToDictionary(folder => folder.Id);

    private static SyncRecordsFlawedException Error(SyncRecordFlaw flaw, Guid subject) => new(flaw, subject);

    /// Whether the Space uses Crest Passwords, and when someone chose, come from
    /// the record once someone chose; where it keeps them only from this device.
    private static (CredentialPreferences Preferences, DateTimeOffset? ModifiedAt) CredentialPreferences(SpaceState? local, SpacePayload remote) {
        var kept = local?.Settings.CredentialPreferences ?? StoredSessionCodec.DefaultCredentialPreferences;
        return remote is { CredentialsEnabled: { } enabled, CredentialsEnabledModifiedAt: { } modifiedAt }
            ? (kept with { IsEnabled = enabled }, modifiedAt.Moment)
            : (kept, local?.Settings.CredentialsEnabledModifiedAt);
    }

    /// The session the Space browses with besides its own, and when someone
    /// chose, come from the record once someone chose; until then the Space
    /// keeps what this device holds. Repair then mends the groups they make.
    private static SpaceMembership? Membership(SpaceState? local, SpacePayload remote) =>
        remote.MembershipModifiedAt is { } modifiedAt
            ? new(remote.PrimarySpaceId, remote.SharedProfileId, modifiedAt.Moment) : local?.Membership;

    /// When someone last chose how the Space blocks content and how long it
    /// keeps what it browses: the record's time, or now when the record's
    /// choice differs from this device's under the same time, since a build
    /// that predates the time changed the choice without it. The Space's group
    /// then takes the later choice.
    private static DateTimeOffset? ProtectionModifiedAt(SpaceState? local, SpacePayload remote, DateTimeOffset now) {
        var chosen = remote.ProtectionModifiedAt?.Moment;
        if (local is null) return chosen;
        var (kept, arrived) = (local.Settings.BrowsingPreferences, remote.BrowsingPreferences);
        var changed = kept.ContentBlocking != arrived.ContentBlocking || kept.DataRetention != arrived.DataRetention;
        return changed && chosen == local.Settings.ProtectionModifiedAt ? now : chosen;
    }

    /// Who may open the Space, and when someone chose. The later choice wins on
    /// every device, since the device that made it authenticated for it, and
    /// its time keeps a stale copy from undoing a newer one. Where neither is
    /// later, as for a record from before locks carried their time, raising
    /// protection always applies and removing it requires this device's grant;
    /// the next upload restores the guarded policy when it was refused.
    private static (SpaceAccessPolicy Policy, DateTimeOffset? ModifiedAt) AccessPolicy(SpaceState? local, SpacePayload remote,
        SpaceAccessAuthority? access) {
        var chosen = remote.AccessPolicyModifiedAt?.Moment;
        if (local is null) return (remote.AccessPolicy, chosen);
        var kept = local.Settings.AccessPolicyModifiedAt;
        if (chosen is { } remoteChoice && (kept is null || remoteChoice > kept)) return (remote.AccessPolicy, chosen);
        if (chosen is not null && kept > chosen) return (local.Settings.AccessPolicy, kept);
        if (local.Settings.AccessPolicy == SpaceAccessPolicy.Open || remote.AccessPolicy != SpaceAccessPolicy.Open)
            return (remote.AccessPolicy, kept);
        if (access is not null) {
            lock (access) {
                if (!access.IsLocked(new(remote.Id, remote.ProfileId), true)) return (remote.AccessPolicy, kept);
            }
        }
        return (local.Settings.AccessPolicy, kept);
    }

    private static SplitGroupState Group(SplitGroupPayload group) => new(group.Id, group.CustomTitle, group.TitleModifiedAt?.Moment,
        group.CustomIconSymbol, group.IconModifiedAt?.Moment, group.Tint, group.TintModifiedAt?.Moment, group.IsCollapsed,
        group.CollapseModifiedAt?.Moment, group.IsCompact, group.CompactModifiedAt?.Moment, group.IsCollapsedToIcons,
        group.IconCollapseModifiedAt?.Moment);

    #endregion

    #region Actions - Folders and tabs

    /// The folders of `space` its `records` and this device hold, leaving out a
    /// hidden one that no tab could sit in, so hidden folders never count
    /// toward the most a Space keeps. A tab or folder in a deleted folder this
    /// device holds counts toward the folders above it, which it moves up to.
    private static List<FolderState> Folders(Guid space, IReadOnlyList<SyncSessionRecord> records, SyncPreferences policy, SpaceState? local,
        IReadOnlyDictionary<Guid, Guid> owners, HashSet<Guid> deleted, IReadOnlySet<Guid> emptied) {
        var colorIds = records.Where(record => record.Kind == SyncRecordKind.Folder && record.SuppliesFolderColor).Select(record => record.Id).ToHashSet();
        IReadOnlyList<FolderState> synced = Payloads<FolderPayload>(records).Where(folder => policy.Includes(folder.Location))
            .OrderBy(folder => folder.OrderToken, StringComparer.Ordinal).ThenBy(folder => folder.Id.ToString("D"), StringComparer.Ordinal)
            .Select(folder => new FolderState(folder.Id, folder.Location, folder.Title, folder.Symbol, colorIds.Contains(folder.Id) ? folder.Color : null, folder.ParentId,
                folder.IsCollapsed, folder.CollapseModifiedAt?.Moment, folder.OrderAnchorTabId, folder.IsGroup, folder.MadeByTidy)).ToArray();
        var places = Payloads<TabPayload>(records).Select(tab => tab.FolderId).Concat((local?.Tabs ?? []).Select(tab => tab.FolderId));
        var bridges = (local?.Folders ?? []).Where(folder => deleted.Contains(folder.Id));
        synced = Shown(synced, new FolderTree([.. synced, .. bridges]).Holding(places), emptied);
        IReadOnlyList<FolderState> resolved;
        try { resolved = FolderTree.SettledGroups(FolderTree.Materialized(space, synced, owners, LocalFolders(local), deleted)); } catch (BrowserRuleException) { throw Error(SyncRecordFlaw.InvalidFolderHierarchy, space); }
        var included = resolved.Select(folder => folder.Id).ToHashSet();
        return [.. resolved, .. (local?.Folders ?? []).Where(folder => !included.Contains(folder.Id) && !policy.Includes(folder.Location))];
    }

    /// `folders` without the hidden ones that hold none of `holding`, the
    /// folders that hold a tab, nor a folder that stays: a group, or a folder
    /// `emptied` names, of the open tabs. Such a folder shows again as soon as
    /// a tab sits in it, and its record stays meanwhile.
    private static List<FolderState> Shown(IReadOnlyList<FolderState> folders, IReadOnlySet<Guid> holding, IReadOnlySet<Guid> emptied) {
        var hidden = new FolderTree(folders).Empty(holding,
            folder => folder.GoesWhenEmptied && ((folder.IsGroup && folder.ParentId is null) || emptied.Contains(folder.Id)));
        return [.. folders.Where(folder => !hidden.Contains(folder.Id))];
    }

    /// The tab `remote` describes, keeping what never syncs from `local`: its
    /// favicon, and the saved page's favicon and accent while the tab still
    /// belongs to the same address. A record without a saved title for its
    /// saved address keeps the one this device holds for that address.
    private static TabState Tab(TabPayload remote, TabState? local, bool archived = false) {
        var savedUrl = !archived && remote.Placement.IsDurable
            ? remote.SavedUrl?.Spelled ?? remote.SavedUrl?.Text ?? remote.Url?.Spelled ?? remote.Url?.Text : null;
        // The record spells the address as sync does, so the local one is compared spelled the same way.
        var sameSavedPage = savedUrl is not null && local?.SavedUrl is { } localSaved
            && (new SyncedAddress(localSaved).Spelled ?? localSaved) == savedUrl;
        return new(remote.Id, remote.Title, remote.Url is { } url ? url.Spelled ?? url.Text : null, remote.NativeContent, savedUrl,
            remote.Symbol, local?.FaviconUrl, local?.IconAccent, local?.StoredIconMode, archived ? TabPlacement.Current : remote.Placement,
            null, archived ? null : remote.SplitGroupId, remote.LastActivatedAt.Moment, remote.PositionModifiedAt?.Moment,
            remote.CustomTitle, remote.TitleModifiedAt?.Moment, remote.KeepsPageLoaded,
            savedUrl is null ? null : SavedPageTitle(remote) ?? (sameSavedPage ? local!.SavedTitle : null),
            sameSavedPage ? local!.SavedFaviconUrl : null, sameSavedPage ? local!.SavedIconAccent : null);
    }

    /// The saved page's title `remote` carries, when it was written for the
    /// address the tab is saved at. A build that changes the saved address
    /// without knowing the title carries the old one forward with its old
    /// address, which no longer counts.
    private static string? SavedPageTitle(TabPayload remote) =>
        remote.SavedTitleUrl is { } titled && titled == remote.SavedUrl ? remote.SavedTitle : null;

    /// The tabs of `space` its `records` and this device hold. A tab whose
    /// folder was deleted, at the time `deletedAt` gives, moves to that
    /// folder's nearest ancestor still here, dated a moment after the copy it
    /// came from was placed, or at the deletion for a copy never moved: its
    /// move wins over that copy, so the tab never comes to name a folder no
    /// device holds, and over no move made since. A tab `away` names is open in
    /// another workspace, so its record opens nothing here.
    private static List<TabState> Tabs(Guid space, IReadOnlyList<SyncSessionRecord> records, SyncPreferences policy, SpaceState? local,
        IReadOnlyList<FolderState> folders, IReadOnlyDictionary<Guid, Guid> owners, IReadOnlyDictionary<Guid, DateTimeOffset> deletedAt,
        IReadOnlySet<Guid>? away) {
        var deleted = deletedAt.Keys.ToHashSet();
        var locals = local?.Tabs ?? [];
        var localOnly = locals.Select((tab, index) => (tab, index)).Where(item => !Portable(item.tab)).ToArray();
        var localOnlyIds = localOnly.Select(item => item.tab.Id).Concat((local?.ArchivedTabs ?? [])
            .Where(archived => !Portable(archived.Tab)).Select(archived => archived.Tab.Id)).ToHashSet();
        var synced = Payloads<TabPayload>(records).Where(tab => Portable(tab) && !localOnlyIds.Contains(tab.Id) && away?.Contains(tab.Id) != true
                && policy.Includes(tab.Placement))
            .OrderBy(tab => tab.OrderToken, StringComparer.Ordinal).ThenBy(tab => tab.Id.ToString("D"), StringComparer.Ordinal)
            .OrderBy(tab => tab.Placement.Rank).ToArray();
        var syncedIds = synced.Select(tab => tab.Id).ToHashSet();
        var result = locals.Where(tab => Portable(tab) && !policy.Includes(tab.Placement) && !syncedIds.Contains(tab.Id)).ToList();
        var byId = locals.ToDictionary(tab => tab.Id);
        var folderIds = folders.Select(folder => folder.Id).ToHashSet();
        var localFolders = LocalFolders(local);
        foreach (var remote in synced) {
            var folder = remote.FolderId;
            var moved = remote.PositionModifiedAt?.Moment;
            if (remote.Placement.HoldsFolders && folder is { } missing && !folderIds.Contains(missing)) {
                if (owners.TryGetValue(missing, out var owner) && owner != space) throw Error(SyncRecordFlaw.DanglingFolder, remote.Id);
                if (!FolderTree.TryPromote(missing, folderIds, localFolders, deleted, out folder)) continue;
                moved = moved is { } placed ? placed.AddMilliseconds(1) : deletedAt[missing];
            }
            var tab = Tab(remote, byId.GetValueOrDefault(remote.Id));
            result.Add(tab with { FolderId = remote.Placement.HoldsFolders ? folder : null, PositionModifiedAt = moved });
        }
        if (!TabPlacement.All.All(placement => placement.Holds(result.Count(tab => tab.Placement == placement))))
            throw Error(SyncRecordFlaw.TooManyPinnedTabs, space);
        foreach (var (tab, index) in localOnly) result.Insert(Math.Min(index, result.Count), tab);
        return result;
    }

    #endregion

    #region Actions - Archive and history

    private static List<ArchivedTabState> Archive(IReadOnlyList<SyncSessionRecord> records, SyncPreferences policy, SpaceState? local,
        IReadOnlyList<TabState> tabs, IIdSource? closureIds) {
        var active = tabs.Select(tab => tab.Id).ToHashSet();
        if (!policy.HistoryAndArchive) return [.. (local?.ArchivedTabs ?? []).Where(archived => !active.Contains(archived.Tab.Id))];
        var byId = (local?.ArchivedTabs ?? []).ToDictionary(archived => archived.Tab.Id);
        var localOnly = byId.Values.Where(archived => !Portable(archived.Tab) && !active.Contains(archived.Tab.Id)).ToArray();
        var localOnlyIds = localOnly.Select(archived => archived.Tab.Id).ToHashSet();
        var remote = Payloads<ArchivePayload>(records).Where(archived => Portable(archived.Tab)
            && !localOnlyIds.Contains(archived.Tab.Id) && !active.Contains(archived.Tab.Id))
            .OrderBy(archived => archived.Tab.OrderToken, StringComparer.Ordinal).ThenBy(archived => archived.Id.ToString("D"), StringComparer.Ordinal);
        var deletions = records.Where(record => record.Kind == SyncRecordKind.Tab
            && record.Tombstone?.Reason.IsExplicit == true).ToDictionary(record => record.Id);
        var localTabs = (local?.Tabs ?? []).Select((tab, index) => (tab, index)).Where(item => Portable(item.tab))
            .ToDictionary(item => item.tab.Id);
        // One group per receiving merge and Space. Only an actual transition
        // from open to archived here qualifies. A deletion that arrived on its
        // own gives us no such transition when the archive arrives later.
        List<(int Row, int Index)> closing = [];
        var result = new List<ArchivedTabState>();
        foreach (var archived in remote) {
            byId.TryGetValue(archived.Id, out var previous);
            // A tab this device cleaned up that the person closed elsewhere is
            // closed here too, or this device would pass the close on as its
            // cleanup.
            var kept = previous?.Reason is { IsCleanup: true } && !archived.Reason.IsCleanup ? null : previous?.Reason;
            var entry = new ArchivedTabState(Tab(archived.Tab, previous?.Tab, archived: true), archived.ArchivedAt.Moment,
                kept ?? ArchiveReason.Received(archived.Reason.IsExplicitDeletion));
            if (!archived.Reason.IsExplicitDeletion && !deletions.ContainsKey(archived.Id)) {
                if (previous?.Closure is { } closure && previous.ArchivedAt == entry.ArchivedAt)
                    entry = entry with { Closure = closure };
                else if (closureIds is not null && policy.CurrentTabs && previous is null
                    && localTabs.TryGetValue(archived.Id, out var open) && !open.tab.Placement.IsDurable)
                    closing.Add((result.Count, open.index));
            }
            result.Add(entry);
        }
        if (closing.Count > 1 && closureIds is not null) {
            var eventId = closureIds.Next();
            foreach (var (row, index) in closing) result[row] = result[row] with { Closure = new(eventId, index) };
        }
        var projected = result.Select(archived => archived.Tab.Id).ToHashSet();
        foreach (var record in deletions.Values) {
            if (projected.Contains(record.Id) || !localTabs.TryGetValue(record.Id, out var open)) continue;
            result.Add(new(open.tab.SavedAt(null) with { Placement = TabPlacement.Current, FolderId = null, SplitGroupId = null },
                record.Tombstone!.DeletedAt.Moment, ArchiveReason.Received(explicitDeletion: true)));
        }
        return [.. result.Concat(localOnly).OrderByDescending(archived => archived.ArchivedAt)];
    }

    private static List<HistoryEntryState> History(IReadOnlyList<SyncSessionRecord> records, SyncPreferences policy, SpaceState? local) {
        if (!policy.HistoryAndArchive) return [.. local?.History ?? []];
        var localOnly = (local?.History ?? []).Where(entry => !SyncedAddress.Includes(entry.Url)).ToArray();
        var localIds = localOnly.Select(entry => entry.Id).ToHashSet();
        var synced = Payloads<HistoryPayload>(records).Where(entry => SyncedAddress.Includes(entry.Url.Text) && !localIds.Contains(entry.Id))
            .OrderByDescending(entry => entry.LastVisitedAt.ReferenceSeconds).ThenBy(entry => entry.Id.ToString("D"), StringComparer.Ordinal)
            .Take(HistoryEntryState.MaximumEntries).Select(entry => new HistoryEntryState(entry.Id, entry.Url.Spelled ?? entry.Url.Text, entry.Title,
                entry.FirstVisitedAt.Moment, entry.LastVisitedAt.Moment, checked((int)entry.VisitCount)));
        return [.. synced.Concat(localOnly).OrderByDescending(entry => entry.LastVisitedAt)];
    }

    #endregion
}
