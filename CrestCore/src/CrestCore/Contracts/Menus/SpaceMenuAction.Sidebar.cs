using CrestCore.Application;

namespace CrestCore.Contracts;

/// The rows a Space's header and the sidebar's empty area offer beside the
/// commands they show. A compact shell's header
/// carries its own window, password, private-tabs and settings entries,
/// which a desktop's shell offers elsewhere.
public sealed partial class SpaceMenuAction {
    #region Static Variables

    /// Makes a folder at the top of the saved tabs, opens the saved tabs so
    /// it shows, and starts renaming it.
    public static readonly SpaceMenuAction NewSavedFolder = new(name: "newSavedFolder", MenuLabel.NewFolder,
        symbol: "folder.badge.plus", offers: Shows,
        allows: scope => scope.Allows(MakingSavedFolder(scope, MenuSpace.CheckIds.Next(), titles: null)),
        perform: (scope, turn) => {
            var folderId = turn.App.Ids.Next();
            if (!turn.TryCommit(MakingSavedFolder(scope, folderId, turn.Place.Context.FolderTitles), announces: false)) return;
            turn.TryCommit(new ExpandSavedTabs(scope.WorkspaceId, scope.Space.Id, IsExpanded: true), announces: false);
            turn.Request(new BeginFolderRename(scope.Space.Id, folderId));
        });

    /// Starts picking the Space's tabs by tapping, where the surface that shows
    /// the menu picks them so.
    public static readonly SpaceMenuAction SelectTabs = Requesting(name: "selectTabs", MenuLabel.StartSelectingTabs,
        symbol: "checkmark.circle", scope => new BeginSidebarPicking(scope.Space.Id),
        offers: scope => Shows(scope) && scope.Surface.StartsPicking);

    /// Sorts the Space's loose open tabs into groups by topic, where the
    /// platform tidies on the device. Whether Tidy is ready and has enough
    /// tabs to sort is the platform's to say, so the menu takes it from the
    /// question, and the platform's Tidy checks again when it runs.
    public static readonly SpaceMenuAction TidyOpenTabs = Requesting(name: "tidyOpenTabs", MenuLabel.TidyOpenTabs,
        symbol: "wand.and.sparkles", scope => new TidyOpenTabs(scope.Space.Id),
        offers: scope => Shows(scope) && scope.Platform.SupportsTabTidying && !scope.IsPrivate);

    public static readonly SpaceMenuAction ShowPasswords = Requesting(name: "showPasswords", MenuLabel.Passwords,
        symbol: "key.fill", scope => new ShowPasswords(scope.Space.Id),
        offers: scope => Shows(scope) && !scope.IsPrivate && (scope.Platform.SupportsCompactHeaderActions
            || (scope.App.HasNativeLoginTestSession && scope.Workspace.Kind.KeepsFile)));

    /// Closes every private tab, offered while private browsing is on.
    public static readonly SpaceMenuAction ClosePrivateTabs = Requesting(name: "closePrivateTabs", MenuLabel.ClosePrivateTabs,
        symbol: "xmark.square", scope => new ClosePrivateBrowsing(scope.WorkspaceId),
        offers: scope => Shows(scope) && scope.Platform.SupportsCompactHeaderActions && scope.IsPrivate, isDestructive: true);

    public static readonly SpaceMenuAction OpenSettings = Requesting(name: "openSettings", MenuLabel.Settings,
        symbol: "gearshape", _ => new OpenSettings(), offers: scope => Shows(scope) && scope.Platform.SupportsCompactHeaderActions);

    /// Opens the Space's settings on its appearance page.
    public static readonly SpaceMenuAction EditSpace = Requesting(name: "editSpace", MenuLabel.EditSpace, symbol: "pencil",
        scope => new OpenSpaceAppearance(scope.Space.Id), offers: Shows);

    /// Makes a Space at the end, which the window shows, and opens its
    /// settings with its name ready to type. A window that borrows its Space
    /// makes none.
    public static readonly SpaceMenuAction NewSpace = Committing(name: "newSpace", MenuLabel.NewSpace, symbol: "plus",
        (scope, ids) => new CreateSpace(scope.WorkspaceId, scope.WindowId ?? Guid.Empty, ids.Next()),
        offers: scope => MakesSpaces(scope),
        then: (_, turn, committed) => Opening(turn, committed.SpaceId), announces: true);

    /// Makes a Sub-Space after this Space, sharing its sign-ins, which the
    /// window shows.
    public static readonly SpaceMenuAction NewSubSpaceHere = Committing(name: "newSubSpaceHere", MenuLabel.NewSubSpace,
        symbol: "plus.square.on.square",
        (scope, ids) => new AddSubSpace(scope.WorkspaceId, scope.WindowId ?? Guid.Empty, ids.Next(), scope.Space.Id),
        offers: scope => MakesSpaces(scope) && !scope.IsPrivate, announces: true);

    #endregion

    #region Actions - Folders

    private static CreateFolder MakingSavedFolder(MenuSpace scope, Guid folderId, NewFolderTitles? titles) => new(scope.WorkspaceId,
        scope.Space.Id, folderId, TabPlacement.Saved, ParentId: null, FolderKind.Folder.NewTitleIn(titles), FolderState.DefaultColor,
        FolderState.DefaultSymbol, [], LeavesSplits: false);

    #endregion

    #region Actions - Spaces

    /// Whether the window that asked can add a Space beside this one, which a
    /// workspace that borrows its Space can't.
    private static bool MakesSpaces(MenuSpace scope) =>
        Shows(scope) && scope.WindowId is not null && scope.Workspace.Kind.OwnsSpaces;

    /// Opens the settings of the Space `spaceId` a row just made, on its
    /// appearance page with its name ready to type.
    private static void Opening(CommandTurn turn, Guid spaceId) {
        turn.Request(new OpenSpaceAppearance(spaceId));
        turn.Request(new BeginSpaceRename(spaceId));
    }

    #endregion
}
