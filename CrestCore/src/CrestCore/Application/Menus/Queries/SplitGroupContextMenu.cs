using CrestCore.Application;

namespace CrestCore.Contracts;

/// The menu of a split's header in the window `WindowId`. A locked Space, or a
/// split the sidebar no longer draws, answers no rows. A platform whose
/// sidebar has a selection engaged asks `SelectionContextMenu` instead.
public sealed record SplitGroupContextMenu(Guid WorkspaceId, Guid WindowId, Guid SpaceId, Guid GroupId,
    SidebarMenuSurface? Surface = null) : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (SplitGroupMenuSubject.Of(app, WorkspaceId, WindowId, SpaceId, GroupId, Surface) is not { } subject) return new([]);
        return new MenuBuilder()
            .Add(SplitGroupMenuAction.Select.Row(subject))
            .Separator()
            .Add(SplitGroupMenuAction.Rename.Row(subject))
            .Add(SplitGroupMenuAction.ChangeIcon.Row(subject))
            .Add(SplitGroupMenuAction.ChangeColor.Row(subject))
            .Separator()
            .Add(SplitGroupMenuAction.SeparateAllTabs.Row(subject))
            .Separator()
            .Add(SplitGroupMenuAction.CloseSplit.Row(subject))
            .Build();
    }

    #endregion
}
