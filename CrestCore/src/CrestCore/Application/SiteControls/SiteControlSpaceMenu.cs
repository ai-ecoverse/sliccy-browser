using CrestCore.Application;

namespace CrestCore.Contracts;

/// The other Spaces that can open the accepted page, as the Mac's SiteControlsSpaceChip lists them.
public sealed record SiteControlSpaceMenu(SiteControlTarget Target) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        var groups = Destinations(app);
        var menu = new MenuBuilder();
        if (groups.Count == 0) return menu.Build();
        menu.Add(new MenuSectionHeaderRow(new MenuSiteControlLabelTitle(SiteControlLabel.OpenThisPageIn)));
        foreach (var group in groups) {
            foreach (var space in group) {
                menu.Add(new MenuActionRow(new MenuLiteralTitle(space.Settings.Name), space.MenuIcon,
                    new SiteControlSpaceChoice(Target, space.Id)));
            }
            menu.Separator();
        }
        return menu.Build();
    }

    /// Reads only the accepted page's own workspace and eligible web address.
    internal IReadOnlyList<IReadOnlyList<SpaceState>> Destinations(CrestApp app) =>
        Subject(app)?.OtherSpaces ?? [];

    internal PageContentMenuSubject? Subject(CrestApp app) =>
        Target.Current(app) is { SiteControlShowsError: false, TabId: not null } page
            ? PageContentMenuSubject.Of(app, page.WindowId, page.Id, page.SiteControlAddress, selectionText: null)
            : null;

    #endregion
}
