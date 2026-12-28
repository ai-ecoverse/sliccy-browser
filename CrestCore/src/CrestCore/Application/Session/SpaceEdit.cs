using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// An intent's work on the tabs and folders of one Space: the Space, its
/// organization the intent edits, and what the window that issued the intent
/// shows next.
internal record SpaceEdit(SpaceState Space, BrowserTabCollection Edited, WindowFollowUp FollowUp) {
    #region Variables

    /// The tab the window shows in the Space, or null for none.
    public Guid? Shown => FollowUp.Window?.Tab(Space.Id);

    #endregion

    #region Actions - Following

    /// The tab the window shows once the tabs `leaving` leave the Space: the
    /// one it showed before, among those that stay; null when the shown tab
    /// stays or nothing qualifies.
    public Guid? FallbackWithout(IReadOnlySet<Guid> leaving) => Shown is { } shown && leaving.Contains(shown)
        ? FollowUp.FallbackAfterDismissing(Space.Id, shown, Space.Tabs.Select(tab => tab.Id).Where(id => !leaving.Contains(id)).ToHashSet())
        : null;

    /// The session with the edited organization, staged as `staging`, with
    /// what the window shows next and what the edit did that the states
    /// cannot tell. Split metadata no tab uses goes with the edit.
    public SessionEdit Result(SessionState basis, SyncStaging staging, SessionTabEvents? events = null, params SpaceState[] alsoEdited) {
        Edited.PruneSplitMetadata();
        return new(basis.Replacing([Edited.Capture(Space), .. alsoEdited]), staging, FollowUp, events);
    }

    #endregion
}
