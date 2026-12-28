using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;

namespace CrestCore.Tests;

public sealed class SyncRebaseTests {
    #region Types

    /// An item of a list a merge rebases, by its identity.
    private sealed record RebasedItem(Guid Id, string Value);

    #endregion

    #region Actions - Tests

    /// A value an edit changed while a merge computed keeps whichever side changed it, or the change both made; two
    /// different changes cannot be carried, and the merge computes again.
    [Fact]
    public void ARebasedValueKeepsWhicheverSideChangedIt() {
        Assert.True(new SyncRebase<int>(Merged: 2, Basis: 1, Edited: 1).TryCarry(out var merged));
        Assert.Equal(2, merged);
        Assert.True(new SyncRebase<int>(Merged: 1, Basis: 1, Edited: 3).TryCarry(out var edited));
        Assert.Equal(3, edited);
        Assert.True(new SyncRebase<int>(Merged: 3, Basis: 1, Edited: 3).TryCarry(out var both));
        Assert.Equal(3, both);
        Assert.False(new SyncRebase<int>(Merged: 2, Basis: 1, Edited: 3).TryCarry(out _));
    }

    /// Edits carry onto a merge item by item: a change or removal of an item the merge left as it was, and an item
    /// added after the one it follows. Edits that move an item, add one the merge added too, or touch or follow an item
    /// the merge changed or removed cannot be carried, and the merge computes again.
    [Fact]
    public void ARebasedListCarriesEditsItemByItemAndRefusesWhatItCannotCarry() {
        var (a, b, c, d, m) = (Item(1, "a"), Item(2, "b"), Item(3, "c"), Item(4, "d"), Item(5, "m"));
        RebasedItem[] basis = [a, b, c];
        IReadOnlyList<RebasedItem>? Carried(RebasedItem[] merged, RebasedItem[] edited) =>
            new SyncListRebase<RebasedItem>(merged, basis, edited, item => item.Id).Carried();
        RebasedItem Changed(RebasedItem item, string value) => item with { Value = value };

        // The merge changed b and added m; the edits changed a, added d after it and removed c.
        Assert.Equal([Changed(a, "a*"), d, Changed(b, "b'"), m], Carried([a, Changed(b, "b'"), c, m], [Changed(a, "a*"), d, b]));
        // The edits removed b and added d in its place.
        Assert.Equal([a, d, c, m], Carried([a, b, c, m], [a, d, c]));
        // Both made the same change.
        Assert.Equal([a, Changed(b, "same"), c], Carried([a, Changed(b, "same"), c], [a, Changed(b, "same"), c]));

        // The edits moved an item the list kept.
        Assert.Null(Carried([a, b, c, m], [b, a, c]));
        // Both added the same item.
        Assert.Null(Carried([a, b, c, m], [a, b, c, Changed(m, "mine")]));
        // The edits changed, or removed, an item the merge changed.
        Assert.Null(Carried([a, Changed(b, "b'"), c], [a, Changed(b, "b*"), c]));
        Assert.Null(Carried([a, Changed(b, "b'"), c], [a, c]));
        // The edits changed an item the merge removed, or added one after it.
        Assert.Null(Carried([a, c], [a, Changed(b, "b*"), c]));
        Assert.Null(Carried([a, c], [a, b, d, c]));
    }

    /// A tab moved to another Space while a merge computed moves there on the merge. An edit that would bring back what
    /// the merge removed, as a tab another device deleted that was moved or archived meanwhile, cannot be carried: the
    /// merge computes again from the edited state, so the journal and the session agree on the tab.
    [Fact]
    public void ARebasedSessionCarriesATabMovedBetweenSpacesButNeverBringsBackOneTheMergeRemoved() {
        var basis = StoredSessionCodec.DecodeSession(Canonical(SessionOf(
            SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102)), TabOf(Fixed(103))]),
            SpaceOf(Fixed(200), Fixed(201), "Other", "book", tabs: [TabOf(Fixed(202))]))));
        var (origin, destination) = (basis.Spaces[0], basis.Spaces[1]);
        var (tab, kept) = (origin.Tabs[0], origin.Tabs[1]);
        var moved = basis with { Spaces = [origin with { Tabs = [kept] }, destination with { Tabs = [.. destination.Tabs, tab] }] };
        var added = kept with { Id = Fixed(104) };

        var carried = (basis with { Spaces = [origin with { Tabs = [tab, kept, added] }, destination] }).Rebased(basis, moved);
        Assert.NotNull(carried);
        Assert.Equal([kept.Id, added.Id], carried.Spaces[0].Tabs.Select(held => held.Id));
        Assert.Equal([Fixed(202), tab.Id], carried.Spaces[1].Tabs.Select(held => held.Id));

        var deleted = basis with { Spaces = [origin with { Tabs = [kept] }, destination] };
        Assert.Null(deleted.Rebased(basis, moved));
        var archived = basis with {
            Spaces = [origin with { Tabs = [kept], ArchivedTabs = [new ArchivedTabState(tab, tab.LastActivatedAt, ArchiveReason.Closed)] }, destination]
        };
        Assert.Null(deleted.Rebased(basis, archived));
    }

    /// A visit made while a merge computed keeps the history newest first on the merge, ahead of an older visit the
    /// merge brought, so the Space's history remembers the visit as its latest.
    [Fact]
    public void ARebasedHistoryStaysNewestFirst() {
        var space = SpaceOf(Fixed(100), Fixed(101), tabs: [TabOf(Fixed(102))]);
        space["history"] = new JsonArray(VisitOf(Fixed(110), "first", last: 50), VisitOf(Fixed(111), "second", last: 40));
        var basis = StoredSessionCodec.DecodeSession(Canonical(SessionOf(space)));
        var held = basis.Spaces[0];
        var (first, second) = (held.History[0], held.History[1]);
        var revisited = first with { LastVisitedAt = first.LastVisitedAt.AddSeconds(20), VisitCount = 2 };
        var remote = first with { Id = Fixed(112), Url = "https://example.com/third", LastVisitedAt = first.LastVisitedAt.AddSeconds(10) };

        var carried = (basis with { Spaces = [held with { History = [remote, first, second] }] })
            .Rebased(basis, basis with { Spaces = [held with { History = [revisited, second] }] });

        Assert.NotNull(carried);
        Assert.Equal([revisited, remote, second], carried.Spaces[0].History);
    }

    #endregion

    #region Actions - Fixtures

    private static RebasedItem Item(int id, string value) => new(Fixed(id), value);

    #endregion
}
