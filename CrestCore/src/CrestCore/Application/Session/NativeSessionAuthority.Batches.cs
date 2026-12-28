using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Types

    /// A selection intent's work: the edit of the Space its window shows, with
    /// the selection resolved there.
    internal sealed record SelectionEdit(SpaceState Space, BrowserTabCollection Edited, WindowFollowUp FollowUp, ResolvedSelection Selected)
        : SpaceEdit(Space, Edited, FollowUp) {
        #region Actions - Following

        /// The tab the window shows once the edit takes the selection away;
        /// see `FallbackWithout`.
        public Guid? Fallback() => FallbackWithout(Selected.MemberIds.ToHashSet());

        #endregion
    }

    #endregion

    #region Actions - Selections

    /// The work of an intent on a selection made in `windowId`'s sidebar: the
    /// window must present the Space, as `Window.Presents` says, and the
    /// selection must hold what the window saw, or it is refused with
    /// `SelectionChanged`.
    internal SelectionEdit Selecting(SessionState basis, Guid windowId, Guid spaceId, TabSelection selection) {
        var followUp = new WindowFollowUp(IssuingWindow(windowId));
        if (followUp.Window?.Presents(basis, spaceId) != true) throw new Rejected(new SelectionChanged());
        var space = Editable(basis, spaceId);
        var edited = Restoring(space);
        return new(space, edited, followUp, edited.Select(selection));
    }

    /// Copies of tabs start from where their sources' pages are now, preferring
    /// the pages `windowId` shows; see `StartFromSourcePage`. Answers what the
    /// copies publish.
    internal SessionTabEvents StartingCopies(SelectionEdit batch, IReadOnlyList<(Guid Source, Guid Copy)> copies, Guid windowId,
        Pages? pages) {
        foreach (var (source, copy) in copies) StartFromSourcePage(batch.Edited.Tab(copy), source, windowId, pages);
        return new([.. copies.Select(pair => new SessionTabCopy(pair.Source, pair.Copy))], null);
    }

    #endregion
}
