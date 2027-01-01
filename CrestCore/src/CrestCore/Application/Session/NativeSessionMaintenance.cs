using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Checkpoint repair and retention operate on detached sessions; a
/// `SessionRepair` mends each Space. Native image bytes never enter the session;
/// the result identifies which live assets to reattach, even when repair changed
/// a colliding tab or Space identity.
public static class NativeSessionMaintenance {
    #region Types

    /// Where a repaired tab's native assets come from.
    internal sealed record TabOrigin(int SpaceIndex, int TabIndex, Guid SourceSpaceId, Guid SourceTabId);

    #endregion

    #region Actions - Session maintenance

    /// Each tab of `repaired` whose identity `Repair` changed, with the tab
    /// whose native assets it keeps.
    internal static IReadOnlyList<(Guid Source, Guid Copy)> Copies(SessionState repaired, IReadOnlyList<TabOrigin> origins) => [.. origins
        .Select(origin => (Source: origin.SourceTabId, Copy: repaired.Spaces[origin.SpaceIndex].Tabs[origin.TabIndex].Id))
        .Where(pair => pair.Source != pair.Copy)];

    /// Gives every Space, its own profile and every tab its own identity,
    /// repairs folder trees, pin limits, split runs, split metadata and the
    /// Spaces' groups, keeps a Space that is being deleted exactly as it was,
    /// and adds a Space when none but the managed one would remain.
    internal static SessionState Repair(SessionState source, DateTimeOffset now, SpaceState? emptySpace, IIdSource ids,
        out IReadOnlyList<TabOrigin> origins) => Repair(source, now, emptySpace, ids, out origins, out _);

    /// `Repair`, with `places` saying where each of `source`'s Spaces stands
    /// in the repaired session, since each group gathers where its primary is.
    internal static SessionState Repair(SessionState source, DateTimeOffset now, SpaceState? emptySpace, IIdSource ids,
        out IReadOnlyList<TabOrigin> origins, out IReadOnlyList<int> places) {
        var pending = source.DeletingSpaceIds;
        var spaces = source.Spaces.ToList();
        if (spaces.All(space => pending.Contains(space.Id) || space.IsManaged)) spaces.Add(SessionRepair.Empty(emptySpace, ids, now));
        var repair = new SessionRepair(ids, now);
        // Cleanup that is under way keeps the Space exactly as it was.
        IReadOnlyList<SpaceState> repaired = [.. spaces.Select((space, spaceIndex) =>
            pending.Contains(space.Id) ? repair.Kept(space, spaceIndex) : repair.Repaired(space, spaceIndex))];
        origins = repair.Origins;
        places = [.. Enumerable.Range(0, source.Spaces.Count)];
        // Each group gathers where its primary is, so the asset references
        // and places follow the Spaces there.
        var grouped = new SpaceGroups(repaired, pending).Regrouped();
        var moved = grouped.Select((space, index) => (space.Id, index)).ToDictionary(pair => pair.Id, pair => pair.index);
        origins = [.. origins.Select(origin => origin with { SpaceIndex = moved[repaired[origin.SpaceIndex].Id] })];
        places = [.. places.Select(index => moved[repaired[index].Id])];
        repaired = grouped;
        // A launch Space that is gone falls back to the first Space that stays.
        var active = repaired.Select(space => space.Id).ToHashSet();
        var launch = source.DefaultSpaceId is { } chosen && active.Contains(chosen)
            ? chosen : repaired.First(space => !pending.Contains(space.Id) && !space.IsManaged).Id;
        return source with { Spaces = repaired, DefaultSpaceId = launch };
    }

    /// Whether `Repair` would leave `space` exactly as it is: its identities,
    /// folder tree, pin limits, split runs and metadata, archive and history.
    internal static bool NeedsNoRepair(SpaceState space, DateTimeOffset now) =>
        new SessionRepair(new SystemIdSource(), now).Repaired(space, 0).Equals(space);

    /// `seed` repaired as a stored session is when it loads, stamped as the
    /// session stores `now`, with the tabs the repair gave new identities.
    /// Throws `Rejected` with `InvalidSession` naming the first rule it
    /// breaks that the repair cannot mend.
    internal static SessionState RepairSeed(SessionState seed, DateTimeOffset now, IIdSource ids, out IReadOnlyList<TabOrigin> origins) {
        var stamped = StoredSessionCodec.Stamp(now);
        SessionState repaired;
        try {
            repaired = Repair(seed, stamped, null, ids, out origins);
        } catch (BrowserRuleException) {
            // A Space whose deletion is under way keeps its identities, so one
            // another Space shares is the seed's to fix.
            throw new Rejected(new InvalidSession(SessionIdentities.Flaw(seed) ?? SessionFlaw.Unreadable));
        }
        return SessionIdentities.Flaw(repaired) is { } flaw ? throw new Rejected(new InvalidSession(flaw)) : repaired;
    }

    /// Removes history and archive records older than each Space keeps them;
    /// a Space that is being deleted keeps everything.
    internal static SessionState Retain(SessionState session, DateTimeOffset at, out bool removed) {
        var pending = session.DeletingSpaceIds;
        bool changed = false;
        IReadOnlyList<SpaceState> spaces = [.. session.Spaces.Select(space => {
            if (pending.Contains(space.Id)) return space;
            var retained = space.Retained(at);
            changed |= !ReferenceEquals(retained, space);
            return retained;
        })];
        removed = changed;
        return session with { Spaces = spaces };
    }

    #endregion
}
