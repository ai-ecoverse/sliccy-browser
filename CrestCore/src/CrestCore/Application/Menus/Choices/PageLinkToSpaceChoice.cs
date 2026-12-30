using CrestCore.Application;

namespace CrestCore.Contracts;

/// Another Space chosen from a page's context menu, to open the link `LinkUrl`
/// on the page `PageId` there: in a Quick Window of that Space's, which Keep
/// moves into it as a tab, or, where a link's menu opens tabs, in a tab.
public sealed record PageLinkToSpaceChoice(Guid PageId, string LinkUrl, Guid SpaceId) : MenuChoice {
    #region Actions - Menus

    /// The rows of the other Spaces: each other Space the link opens in, named and
    /// drawn as the Space, with a separator between Spaces that browse with
    /// different profiles.
    internal static void AddRows(MenuBuilder spaces, PageContentMenuSubject subject) {
        foreach (var run in subject.OtherSpaces) {
            spaces.Separator();
            foreach (var space in run)
                spaces.Add(new MenuActionRow(new MenuLiteralTitle(space.Settings.Name), space.MenuIcon,
                    new PageLinkToSpaceChoice(subject.Page.Id, subject.Link!, space.Id)));
        }
    }

    #endregion

    #region Actions - Choosing

    /// Opens the link in the Space, while the page still offers it.
    internal override void Perform(CommandTurn turn) {
        if (PageContentMenuSubject.Of(turn.App, turn.WindowId, PageId, LinkUrl, selectionText: null) is { } subject
            && subject.OtherSpaces.Any(run => run.Any(space => space.Id == SpaceId))) {
            if (subject.OpensLinksInTabs) subject.OpenTab(subject.Link!, SpaceId, turn);
            else turn.Request(new OpenQuickWindow(SpaceId, subject.Link));
        }
    }

    #endregion
}
