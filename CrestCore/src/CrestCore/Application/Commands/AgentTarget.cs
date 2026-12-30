using CrestCore.Contracts;

namespace CrestCore.Application;

/// The tab an agent's command acts on, in the Space that holds it, which the
/// core checked the agent reaches. No window need show it.
internal sealed record AgentTarget(Guid WorkspaceId, SpaceState Space, TabState Tab) {
    #region Actions - Reading

    /// The tab as commands judge what they can do with it, with no window
    /// about it: nothing to step to or to split with, and room to pin it until
    /// the pinning itself says otherwise.
    internal WindowCommandFacts Facts(bool isPrivate) => new(Space.Id, isPrivate, Tab, Space.ArchivedTabs.Count > 0, TabCount: 0,
        StepsToTab: false, NumbersReachTab: false, SpaceCount: 0, HasRecentTab: false,
        ClearCurrentTabs.ClearsOthers(Space, Tab.Id), ClearCurrentTabs.ClearsAll(Space), HasSplitCandidate: false,
        new SplitRoom(Index: 0, Count: 0), HasOpenFolder: false, HasPinnedRoom: true, TabPlacement.PinnedCapacity);

    #endregion
}
