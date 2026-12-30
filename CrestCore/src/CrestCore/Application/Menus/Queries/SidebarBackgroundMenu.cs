using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of the empty area of a Space's sidebar in the window `Context`
/// names: what the Space offers, then the layout editor, which changes every
/// window, where the device has one and `Surface` stands in a layout. A locked
/// Space answers no rows.
public sealed record SidebarBackgroundMenu(Guid WorkspaceId, Guid SpaceId, CommandContext Context, SidebarMenuSurface? Surface = null)
    : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (MenuSpace.Unlocked(app, WorkspaceId, Context.WindowId, SpaceId, Surface) is not { } scope) return new([]);
        var subject = new CommandMenuSubject(new(app, Context));
        return new MenuBuilder()
            .Add(SpaceMenuAction.EditSpace.Row(scope))
            .Add(subject.Row(BrowserCommand.CollapseAllFolders))
            .Add(SpaceMenuAction.NewSpace.Row(scope))
            .Add(SpaceMenuAction.NewSubSpaceHere.Row(scope))
            .Separator()
            .Add(scope.Surface.CustomizesLayout ? subject.Row(BrowserCommand.CustomizeLayout) : null)
            .Build();
    }

    #endregion
}
