using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Each Space confirmation and lock-removal platform action carries the intent
/// that applies the change, the Spaces to unlock first and whether it
/// destroys anything, and asks nothing when the Space it names has gone
/// meanwhile.
public sealed class SpaceQuestionTests {
    #region Actions - Space questions

    /// Deleting a Space alone, a Sub-Space, a primary handing its group over,
    /// and a primary with its Sub-Spaces each send the intent that deletes just
    /// what the question named.
    [Fact]
    public void DeletingSpacesCarriesTheIntentThatDeletesWhatItNames() {
        var (work, clientA, clientB, personal) = (Fixed(4_100), Fixed(4_101), Fixed(4_102), Fixed(4_103));
        var (workProfile, clientAProfile, clientBProfile, personalProfile) = (Fixed(4_110), Fixed(4_111), Fixed(4_112), Fixed(4_113));
        var (workPin, clientATab, clientBTab, personalTab) = (Fixed(4_120), Fixed(4_121), Fixed(4_122), Fixed(4_123));

        TestDevice MakeDevice() => new(SessionOf(
            SpaceOf(work, workProfile, "Work", tabs: [TabOf(workPin, placement: "pinned")]),
            Joined(SpaceOf(clientA, clientAProfile, "Client A", tabs: [TabOf(clientATab)]), work, workProfile, at: 100),
            Joined(SpaceOf(clientB, clientBProfile, "Client B", tabs: [TabOf(clientBTab)]), work, workProfile, at: 100),
            SpaceOf(personal, personalProfile, "Personal", tabs: [TabOf(personalTab)])));

        // Standalone Space: deletes Space and its data.
        using (var device = MakeDevice()) {
            var window = device.Open(personal, (personal, personalTab));
            var action = Assert.IsType<ConfirmDeleteSpace>(
                ChooseSpaceAction(device, window, personal, SpaceMenuAction.Delete));
            Assert.True(action.Question.IsDestructive);
            Assert.Empty(action.UnlockingSpaceIds);
            Assert.Empty(action.Successors);

            device.Send(action.Question.Intent);
            var deletion = device.Authority.Current.PendingDeletion(personal)!;
            Assert.Equal([personalProfile], deletion.Erasing);
            Assert.Equal([work, clientA, clientB], device.Authority.Current.StayingSpaces.Select(space => space.Id));
            Assert.Equal(work, device.Space(window));
        }

        // Sub-Space: deletes its tabs, leaves primary's profile untouched, erases its own unused profile.
        using (var device = MakeDevice()) {
            var window = device.Open(clientB, (clientB, clientBTab));
            var action = Assert.IsType<ConfirmDeleteSpace>(
                ChooseSpaceAction(device, window, clientB, SpaceMenuAction.Delete));
            Assert.True(action.Question.IsDestructive);
            Assert.Empty(action.UnlockingSpaceIds);
            Assert.Empty(action.Successors);

            device.Send(action.Question.Intent);
            var deletion = device.Authority.Current.PendingDeletion(clientB)!;
            Assert.Equal([clientBProfile], deletion.Erasing);
            Assert.Equal([work, clientA, personal], device.Authority.Current.StayingSpaces.Select(space => space.Id));
        }

        // Primary with several Sub-Spaces deleted together: deletes the whole group.
        using (var device = MakeDevice()) {
            var window = device.Open(work, (work, workPin));
            var action = Assert.IsType<ConfirmDeleteSpaceWithSubSpaces>(
                ChooseSpaceAction(device, window, work, SpaceMenuAction.DeleteWithSubSpaces));
            Assert.True(action.Question.IsDestructive);

            device.Send(action.Question.Intent);
            var session = device.Authority.Current;
            Assert.Equal([personal], session.StayingSpaces.Select(space => space.Id));
            Assert.Equal([clientA, clientB, work], session.SpaceDeletions.Select(deletion => deletion.SpaceId));
            Assert.Equal([clientAProfile], session.PendingDeletion(clientA)!.Erasing);
            Assert.Equal([clientBProfile], session.PendingDeletion(clientB)!.Erasing);
            Assert.Equal([workProfile], session.PendingDeletion(work)!.Erasing);
            Assert.Equal(personal, device.Space(window));
        }

        // Primary deleted alone: names successors, unlocks the primary, and hands the group and pins to the chosen one.
        using (var device = MakeDevice()) {
            var window = device.Open(work, (work, workPin));
            var action = Assert.IsType<ConfirmDeleteSpace>(
                ChooseSpaceAction(device, window, work, SpaceMenuAction.Delete));
            Assert.True(action.Question.IsDestructive);
            Assert.Equal([work], action.UnlockingSpaceIds);
            Assert.Equal([clientA, clientB], action.Successors.Select(successor => successor.SpaceId));
            Assert.Equal(["Client A", "Client B"], action.Successors.Select(successor => successor.Name));

            device.Send(action.Successors[1].Intent);
            var session = device.Authority.Current;
            Assert.Equal([clientB, clientA, personal], session.StayingSpaces.Select(space => space.Id));
            Assert.Equal(clientB, session.PendingDeletion(work)!.SuccessorId);
            Assert.Empty(session.PendingDeletion(work)!.Erasing);
            Assert.Equal(workProfile, session.Space(clientB)!.ProfileId);
            Assert.Equal(clientB, session.Space(clientA)!.PrimaryId);
            Assert.Contains(session.Space(clientB)!.Tabs, tab => tab.Id == workPin && tab.IsPinned);
            Assert.DoesNotContain(session.Space(work)!.Tabs, tab => tab.IsPinned);
            Assert.Equal(clientB, device.Space(window));
        }
    }

    /// Joining a Space to another's group and separating a Sub-Space carry the
    /// Spaces to unlock and the intent, and confirming applies each change.
    [Fact]
    public void JoiningAndSeparatingCarriesTheSpacesToUnlockAndTheIntents() {
        var (work, personal) = (Fixed(4_200), Fixed(4_201));
        var (workProfile, personalProfile) = (Fixed(4_210), Fixed(4_211));
        var (workTab, personalTab) = (Fixed(4_220), Fixed(4_221));
        using var device = new TestDevice(SessionOf(
            SpaceOf(work, workProfile, "Work", tabs: [TabOf(workTab)]),
            SpaceOf(personal, personalProfile, "Personal", tabs: [TabOf(personalTab)])));
        var window = device.Open(personal, (personal, personalTab));
        var context = new CommandContext(window, PageId: null, InterfaceLayoutDirection.LeftToRight);

        var join = Assert.IsType<ConfirmJoinSpaceGroup>(Assert.IsType<PlatformActionRequested>(
            Assert.Single(device.Send(new ChooseMenuEntry(new JoinSpaceGroupChoice(device.Workspace, personal, work), context)))).Action);
        Assert.False(join.Question.IsDestructive);
        Assert.Equal([personal, work], join.UnlockingSpaceIds);

        device.Send(join.Question.Intent);
        var joined = device.Authority.Current.Space(personal)!;
        Assert.Equal(work, joined.PrimaryId);
        Assert.Equal(workProfile, joined.ProfileId);
        Assert.Contains(joined.Tabs, tab => tab.Id == personalTab);

        var separate = Assert.IsType<ConfirmSeparateSpace>(
            ChooseSpaceAction(device, window, personal, SpaceMenuAction.SeparateFromPrimary));
        Assert.False(separate.Question.IsDestructive);
        Assert.Equal([personal], separate.UnlockingSpaceIds);

        device.Send(separate.Question.Intent);
        var separated = device.Authority.Current.Space(personal)!;
        Assert.Null(separated.PrimaryId);
        Assert.Equal(personalProfile, separated.ProfileId);
        Assert.Contains(separated.Tabs, tab => tab.Id == personalTab);
    }

    /// Removing a Space's lock carries the intent that opens the Space once
    /// authenticated.
    [Fact]
    public void RemovingASpaceLockCarriesTheIntentThatOpensIt() {
        var (work, personal) = (Fixed(4_300), Fixed(4_301));
        using var device = new TestDevice(SessionOf(
            Locked(SpaceOf(work, Fixed(4_310), "Work", tabs: [TabOf(Fixed(4_320))])),
            SpaceOf(personal, Fixed(4_311), "Personal", tabs: [TabOf(Fixed(4_321))])));
        var window = device.Open(personal, (personal, Fixed(4_321)));

        var removal = Assert.IsType<BeginSpaceLockRemoval>(
            ChooseSpaceAction(device, window, work, SpaceMenuAction.TurnLockOff));
        Assert.Equal(work, removal.SpaceId);

        Unlock(device.Send, device.Workspace, work);
        device.Send(removal.Intent);
        Assert.False(device.Authority.Current.Space(work)!.Settings.RequiresAuthentication);
    }

    /// Asking for a Space question after the Space (or target group) has gone
    /// does nothing and leaves the session unchanged.
    [Fact]
    public void QuestionsAboutAGoneSpaceDoNothing() {
        var (work, gone) = (Fixed(4_400), Fixed(4_401));
        using var device = new TestDevice(SessionOf(
            SpaceOf(work, Fixed(4_410), "Work", tabs: [TabOf(Fixed(4_420))])));
        var window = device.Open(work, (work, Fixed(4_420)));
        var context = new CommandContext(window, PageId: null, InterfaceLayoutDirection.LeftToRight);

        IReadOnlyList<MenuChoice> choices = [
            new SpaceMenuChoice(device.Workspace, gone, SpaceMenuAction.Delete),
            new SpaceMenuChoice(device.Workspace, gone, SpaceMenuAction.DeleteWithSubSpaces),
            new SpaceMenuChoice(device.Workspace, gone, SpaceMenuAction.SeparateFromPrimary),
            new SpaceMenuChoice(device.Workspace, gone, SpaceMenuAction.TurnLockOff),
            new JoinSpaceGroupChoice(device.Workspace, gone, work),
            new JoinSpaceGroupChoice(device.Workspace, work, gone)
        ];
        foreach (var choice in choices) {
            Assert.Empty(device.Send(new ChooseMenuEntry(choice, context)));
        }
    }

    #endregion

    #region Actions - Fixtures

    private static PlatformAction ChooseSpaceAction(TestDevice device, Guid window, Guid spaceId, SpaceMenuAction action) {
        var context = new CommandContext(window, PageId: null, InterfaceLayoutDirection.LeftToRight);
        var change = Assert.Single(device.Send(new ChooseMenuEntry(
            new SpaceMenuChoice(device.Workspace, spaceId, action), context)));
        return Assert.IsType<PlatformActionRequested>(change).Action;
    }

    #endregion
}
