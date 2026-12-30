using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// Behavioral contracts for Getting Started practice actions and refusals.
public sealed class GettingStartedPracticeTests {
    #region Actions - Practice Actions

    /// Each practice action leaves the exact workspace state every guide
    /// teaches, and re-running idempotent actions emits no further changes.
    [Fact]
    public void PracticeActionsLeaveMacStateAndAreIdempotent() {
        using var app = NewApp();
        var (workspaceId, windowId, spaceId) = OpenPractice(app);

        // Pin Gmail moves Mail to Pinned; re-pinning is a no-op.
        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.PinMail));
        var afterPin = PracticeSpace(app, workspaceId);
        Assert.Equal(TabPlacement.Pinned, TabByUrl(afterPin, PracticeTab.Mail).Placement);
        Assert.Empty(app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.PinMail)));

        // Save A weekend away moves Trail to Saved (top-level when no saved folder exists).
        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SaveTrail));
        var afterSave = PracticeSpace(app, workspaceId);
        var savedTrail = TabByUrl(afterSave, PracticeTab.Trail);
        Assert.Equal(TabPlacement.Saved, savedTrail.Placement);
        Assert.Null(savedTrail.FolderId);
        Assert.Empty(app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SaveTrail)));

        // Add folder creates top-level saved "Weekends" with default color and symbol once.
        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.AddFolder));
        var afterAdd = PracticeSpace(app, workspaceId);
        var weekends = Assert.Single(afterAdd.Folders);
        Assert.Equal("Weekends", weekends.Title);
        Assert.Equal(TabPlacement.Saved, weekends.Location);
        Assert.Null(weekends.ParentId);
        Assert.Equal(FolderState.DefaultColor, weekends.Color);
        Assert.Equal(FolderState.DefaultSymbol, weekends.Symbol);
        Assert.Empty(app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.AddFolder)));

        // Nest folder creates saved "Ideas" inside "Weekends" with default color and symbol once.
        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.NestFolder));
        var afterNest = PracticeSpace(app, workspaceId);
        Assert.Equal(2, afterNest.Folders.Count);
        var ideas = Assert.Single(afterNest.Folders, folder => folder.ParentId == weekends.Id);
        Assert.Equal("Ideas", ideas.Title);
        Assert.Equal(TabPlacement.Saved, ideas.Location);
        Assert.Equal(FolderState.DefaultColor, ideas.Color);
        Assert.Equal(FolderState.DefaultSymbol, ideas.Symbol);
        Assert.Empty(app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.NestFolder)));

        // Fresh practice: NestFolder alone creates both Weekends and Ideas in one edit.
        var (nestWorkspace, nestWindow, _) = OpenPractice(app);
        _ = app.Send(new PerformPracticeAction(nestWorkspace, nestWindow, PracticeAction.NestFolder));
        var nestedSpace = PracticeSpace(app, nestWorkspace);
        var nestedParent = Assert.Single(nestedSpace.Folders, folder => folder.ParentId is null);
        var nestedChild = Assert.Single(nestedSpace.Folders, folder => folder.ParentId == nestedParent.Id);
        Assert.Equal("Weekends", nestedParent.Title);
        Assert.Equal("Ideas", nestedChild.Title);

        // SaveTrail when a saved folder already exists places Trail in the first saved folder.
        _ = app.Send(new PerformPracticeAction(nestWorkspace, nestWindow, PracticeAction.SaveTrail));
        var trailInFolder = TabByUrl(PracticeSpace(app, nestWorkspace), PracticeTab.Trail);
        Assert.Equal(TabPlacement.Saved, trailInFolder.Placement);
        Assert.Equal(nestedParent.Id, trailInFolder.FolderId);

        // ClearOtherTabs archives all open tabs except the shown one, leaving durable tabs intact.
        var (clearWorkspace, clearWindow, clearSpaceId) = OpenPractice(app);
        var mailId = TabByUrl(PracticeSpace(app, clearWorkspace), PracticeTab.Mail).Id;
        _ = app.Send(new ShowTab(clearWindow, clearSpaceId, mailId));
        _ = app.Send(new PerformPracticeAction(clearWorkspace, clearWindow, PracticeAction.ClearOtherTabs));
        var clearedSpace = PracticeSpace(app, clearWorkspace);
        var remainingOpen = Assert.Single(clearedSpace.Tabs, tab => !tab.Placement.IsDurable);
        Assert.Equal(mailId, remainingOpen.Id);
        Assert.Equal(2, clearedSpace.ArchivedTabs.Count);

        // SplitExampleTabs joins Packing list to A weekend away in a split and focuses Packing list.
        var (splitWorkspace, splitWindow, _) = OpenPractice(app);
        _ = app.Send(new PerformPracticeAction(splitWorkspace, splitWindow, PracticeAction.SplitExampleTabs));
        var splitSpace = PracticeSpace(app, splitWorkspace);
        var splitTrail = TabByUrl(splitSpace, PracticeTab.Trail);
        var splitPacking = TabByUrl(splitSpace, PracticeTab.Packing);
        Assert.NotNull(splitTrail.SplitGroupId);
        Assert.Equal(splitTrail.SplitGroupId, splitPacking.SplitGroupId);
        _ = spaceId;
    }

    #endregion

    #region Actions - Refusals

    /// Practice actions refuse with existing rejections when the workspace is
    /// not a practice workspace or required tabs are missing.
    [Fact]
    public void PracticeActionsRefuseWhenRequiredStateIsMissing() {
        using var app = NewApp();

        // Non-practice workspace is refused with UnknownWorkspace.
        var privateOpened = app.Send(new OpenWorkspace(WorkspaceKind.Private, Seed: null))
            .OfType<WorkspaceOpened>().Single();
        var privateWindow = Guid.NewGuid();
        _ = app.Send(new OpenWindow(privateWindow, privateOpened.WorkspaceId, Saved: false, CopyingWindowId: null,
            ShowingSpaceId: null, ShowingTabs: [], RestoresTabs: true));
        Assert.IsType<UnknownWorkspace>(Assert.Throws<Rejected>(() =>
            app.Send(new PerformPracticeAction(privateOpened.WorkspaceId, privateWindow, PracticeAction.PinMail))).Rejection);

        // Missing Gmail refuses PinMail with UnknownTab.
        var (workspaceId, windowId, spaceId) = OpenPractice(app);
        var mail = TabByUrl(PracticeSpace(app, workspaceId), PracticeTab.Mail);
        _ = app.Send(new DeleteTab(workspaceId, windowId, spaceId, mail.Id));
        Assert.IsType<UnknownTab>(Assert.Throws<Rejected>(() =>
            app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.PinMail))).Rejection);

        // Missing Trail refuses SaveTrail and SplitExampleTabs with UnknownTab.
        var trail = TabByUrl(PracticeSpace(app, workspaceId), PracticeTab.Trail);
        _ = app.Send(new DeleteTab(workspaceId, windowId, spaceId, trail.Id));
        Assert.IsType<UnknownTab>(Assert.Throws<Rejected>(() =>
            app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SaveTrail))).Rejection);
        Assert.IsType<UnknownTab>(Assert.Throws<Rejected>(() =>
            app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SplitExampleTabs))).Rejection);

        // With only one open tab left (Packing), ClearOtherTabs is refused with NoCurrentTabs.
        var packing = TabByUrl(PracticeSpace(app, workspaceId), PracticeTab.Packing);
        _ = app.Send(new ShowTab(windowId, spaceId, packing.Id));
        Assert.IsType<NoCurrentTabs>(Assert.Throws<Rejected>(() =>
            app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.ClearOtherTabs))).Rejection);
    }

    /// Splitting the example tabs again shows the split they already form, from
    /// whichever tab the window shows, and leaves the tabs as they are.
    [Fact]
    public void SplittingTheExampleTabsAgainShowsTheirSplit() {
        using var app = NewApp();
        var (workspaceId, windowId, spaceId) = OpenPractice(app);
        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SplitExampleTabs));
        var split = PracticeSpace(app, workspaceId);
        _ = app.Send(new ShowTab(windowId, spaceId, TabByUrl(split, PracticeTab.Mail).Id));

        _ = app.Send(new PerformPracticeAction(workspaceId, windowId, PracticeAction.SplitExampleTabs));

        Assert.Equal(TabByUrl(split, PracticeTab.Trail).Id, app.Device.Opened(windowId).Tab(spaceId));
        Assert.Equal(split.Tabs.Select(tab => (tab.Id, tab.SplitGroupId)),
            PracticeSpace(app, workspaceId).Tabs.Select(tab => (tab.Id, tab.SplitGroupId)));
    }

    #endregion

    #region Actions - Setup

    private static CrestApp NewApp() =>
        new(new AppConfiguration(StorageDirectory: null, DevicePlatform.Windows, ImportNames: null,
            Languages: ["en"], FilterResourcesUrl: null));

    private static (Guid WorkspaceId, Guid WindowId, Guid SpaceId) OpenPractice(CrestApp app) {
        var opened = app.Send(new OpenWorkspace(WorkspaceKind.Practice, Seed: null))
            .OfType<WorkspaceOpened>().Single();
        var windowId = Guid.NewGuid();
        _ = app.Send(new OpenWindow(windowId, opened.WorkspaceId, Saved: false, CopyingWindowId: null,
            ShowingSpaceId: null, ShowingTabs: [], RestoresTabs: true));
        return (opened.WorkspaceId, windowId, opened.Session.Spaces[0].Id);
    }

    private static SpaceState PracticeSpace(CrestApp app, Guid workspaceId) =>
        app.Device.Workspace(workspaceId).Current.Spaces[0];

    private static TabState TabByUrl(SpaceState space, PracticeTab target) =>
        space.Tabs.Single(tab => tab.Url == target.Url);

    #endregion
}
