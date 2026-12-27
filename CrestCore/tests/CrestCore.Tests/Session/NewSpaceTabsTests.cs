using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// The tabs a new Space starts with: every new ordinary Space, whether a first
/// launch makes it, a person adds it or its Sub-Space, or setup makes it by
/// hand, keeps SLICC pinned beside its Start Page, and its window shows the
/// Start Page. A private Space starts with the Start Page alone.
public sealed class NewSpaceTabsTests {
    #region Actions - New Space Tabs

    [Fact]
    public void NewSpacesKeepSliccPinnedAndOpenOnTheirStartPage() {
        StartsWithSliccAndStartPage(Assert.Single(FirstSession.FirstInstall(Guid.NewGuid, DateTimeOffset.UnixEpoch).Spaces));

        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        var window = device.Showing(session);
        var created = Guid.NewGuid();
        device.Send(new CreateSpace(device.Workspace, window, created));
        var space = device.Authority.Current.Space(created)!;
        StartsWithSliccAndStartPage(space);
        Assert.Equal(space.Tabs[1].Id, device.Tab(window, created));

        // A Sub-Space that copies its Space's pins holds the one SLICC it copied.
        device.Send(new SetSeparatePinnedTabs(device.Workspace, created, Separates: true));
        var subSpace = Guid.NewGuid();
        device.Send(new AddSubSpace(device.Workspace, window, subSpace, created));
        var member = device.Authority.Current.Space(subSpace)!;
        StartsWithSliccAndStartPage(member);
        Assert.Equal(member.Tabs[1].Id, device.Tab(window, subSpace));

        device.Send(new StartSetup(device.Workspace, SetupEntry.FirstRun));
        var draft = device.Send(new AddSetupSpace(Guid.NewGuid())).OfType<SetupDraftChanged>().Single().Draft!;
        device.Send(new FinishSetup(window));
        StartsWithSliccAndStartPage(device.Authority.Current.Space(draft.Spaces.Single(entry => entry.IsNew).SpaceId)!);

        using var privately = new TestDevice(session, WorkspaceKind.Private);
        var privateWindow = privately.Open(null);
        var privateSpace = Guid.NewGuid();
        privately.Send(new CreateSpace(privately.Workspace, privateWindow, privateSpace));
        Assert.True(Assert.Single(privately.Authority.Current.Space(privateSpace)!.Tabs).IsStartPage);
    }

    /// `space` holds SLICC pinned at its address, then one open Start Page.
    private static void StartsWithSliccAndStartPage(SpaceState space) => Assert.Collection(space.Tabs,
        slicc => Assert.Equal((TabPlacement.Pinned, "SLICC", "https://www.sliccy.ai/7/", "https://www.sliccy.ai/7/"),
            (slicc.Placement, slicc.Title, slicc.Url, slicc.SavedAddress)),
        start => Assert.Equal((true, TabPlacement.Current), (start.IsStartPage, start.Placement)));

    #endregion
}
