using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;
using static CrestCore.Tests.SyncFixtures;

namespace CrestCore.Tests;

/// Intents on the tabs and folders a person selected together: what each
/// does, which tab the window shows afterwards, and the rules that refuse a
/// selection, which change nothing.
public sealed class BatchIntentTests {
    [Fact]
    public void DeletingAFolderWithItsContentsArchivesEveryTabInsideItAndLeavesTheRestAlone() {
        var f = new BatchSpace();
        var inner = f.Nest();
        using var device = new TestDevice(f.Session);
        var (core, sync) = (device.Authority, Syncing(device.Authority));
        var window = device.Open(f.Space, (f.Space, f.Open));
        device.Send(new ShowTab(window, f.Space, inner.Right));
        var unknown = Guid.NewGuid();
        var before = core.Current;

        Assert.Equal(unknown, Assert.IsType<UnknownFolder>(device.Query(new CanSend(
            new DeleteFolderAndContents(device.Workspace, window, f.Space, unknown))).Refusal).FolderId);
        Assert.Same(before, core.Current);

        device.Send(new DeleteFolderAndContents(device.Workspace, window, f.Space, f.OpenFolder));
        var space = core.Current.Spaces[0];
        // No folder of the subtree is left, and every tab it held, split
        // members included, is in the archive as an open tab.
        Assert.Equal([f.SavedFolder], space.Folders.Select(folder => folder.Id));
        var deleted = space.ArchivedTabs.TakeLast(3).ToArray();
        Assert.Equal([f.Filed, inner.Left, inner.Right], deleted.Select(entry => entry.Tab.Id));
        Assert.All(deleted, entry => Assert.Equal((ArchiveReason.Deleted, TabPlacement.Current, (Guid?)null, (Guid?)null),
            (entry.Reason, entry.Tab.Placement, entry.Tab.FolderId, entry.Tab.SplitGroupId)));
        // The tabs outside it, and their split, stay as they were.
        Assert.Equal([f.Pinned, f.Saved, f.Open, f.Left, f.Right, f.Last], Tabs(core));
        Assert.Equal(before.Spaces[0].Tabs.Take(6), space.Tabs);
        Assert.Equal([f.Split], space.SplitGroups.Select(group => group.Id));
        // The window showed a deleted tab, and returns to the one it showed before.
        Assert.Equal(f.Open, device.Tab(window, f.Space));
        foreach (var (kind, id) in new[] { ("folder", f.OpenFolder), ("folder", inner.Folder), ("tab", f.Filed), ("tab", inner.Left),
            ("tab", inner.Right) })
            Assert.Equal("explicitDelete", Journaled(sync, kind, id)["tombstone"]!["reason"]!.GetValue<string>());
    }

    [Fact]
    public void DeletingAFolderLeavesAWindowOnAnotherTabOrOnNoneWhereItIs() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var onNone = device.Open(f.Space, (f.Space, null));
        var onAnother = device.Open(f.Space, (f.Space, f.Last));

        device.Send(new DeleteFolderAndContents(device.Workspace, onNone, f.Space, f.OpenFolder));

        Assert.Null(device.Tab(onNone, f.Space));
        Assert.Equal(f.Last, device.Tab(onAnother, f.Space));
    }

    [Fact]
    public void DeletingASelectionIsSavedWithItsTombstonesBeforeItReturns() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var (core, sync) = (device.Authority, Syncing(device.Authority));
        var window = device.Open(f.Space, (f.Space, f.Saved));
        var staged = sync.Snapshot;

        device.Send(new DeleteTabs(device.Workspace, window, f.Space, Picking(f.Saved, f.Pinned)));
        // The deletion staged with the intent, not once edits paused.
        Assert.NotSame(staged, sync.Snapshot);
        var deleted = core.Current.Spaces[0].ArchivedTabs.TakeLast(2).ToArray();
        Assert.Equal([f.Pinned, f.Saved], deleted.Select(entry => entry.Tab.Id));
        Assert.All(deleted, entry => Assert.Equal((ArchiveReason.Deleted, TabPlacement.Current, (Guid?)null),
            (entry.Reason, entry.Tab.Placement, entry.Tab.FolderId)));
        // The window showed a deleted tab, and returns to the one it opened on.
        Assert.Equal(f.Open, device.Tab(window, f.Space));
        var records = JsonNode.Parse(sync.Snapshot.Read())!["records"]!.AsArray();
        foreach (var id in new[] { f.Saved, f.Pinned }) {
            var record = records.Single(record => record!["id"]!["kind"]!.GetValue<string>() == "tab"
                && Guid.Parse(record["id"]!["value"]!.GetValue<string>()) == id)!;
            Assert.Equal("explicitDelete", record["tombstone"]!["reason"]!.GetValue<string>());
        }
    }

    [Fact]
    public void ASelectionThatChangedSinceTheWindowSawItIsRefused() {
        var f = new BatchSpace();
        using var device = new TestDevice(f.Session);
        var core = device.Authority;
        var window = device.Open(f.Space, (f.Space, f.Open));
        var elsewhere = device.Open(f.Other);
        KeepTabsLoaded Keeping(TabSelection selection, Guid? from = null) => new(device.Workspace, from ?? window, f.Space, selection, true);
        var before = core.Current;

        // The folder holds a tab the window did not see, a tab is gone, or the
        // window shows another Space.
        Assert.IsType<SelectionChanged>(Assert.Throws<Rejected>(() => device.Send(Keeping(new([], [f.OpenFolder], [])))).Rejection);
        Assert.IsType<SelectionChanged>(device.Query(new CanSend(Keeping(Picking(f.Open, Guid.NewGuid())))).Refusal);
        Assert.IsType<SelectionChanged>(device.Query(new CanSend(Keeping(Picking(f.Open), elsewhere))).Refusal);
        Assert.Same(before, core.Current);

        // A folder's tabs keep their pages loaded with the rest.
        device.Send(Keeping(new([f.Open], [f.OpenFolder], [f.Open, f.Filed])));
        Assert.All(core.Current.Spaces[0].Tabs.Where(tab => tab.Id == f.Open || tab.Id == f.Filed), tab => Assert.True(tab.KeepsPageLoaded));
        device.Send(new SeparateSplits(device.Workspace, window, f.Space, Picking(f.Left, f.Right)));
        Assert.All(core.Current.Spaces[0].Tabs, tab => Assert.Null(tab.SplitGroupId));
    }
}
