namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    // Closes every open folder of the shown Space, however deep. It came after
    // people could customize, so it waits for the keys a person chooses.
    public static readonly BrowserCommand CollapseAllFolders = new(Kinds.CollapseAllFolders, name: "collapseAllFolders",
        CommandSection.Folders, title: "Collapse All Folders", symbol: "rectangle.compress.vertical",
        searchTerms: "close fold folders sidebar tidy", needs: [CommandNeed.Unlocked, CommandNeed.OpenFolder],
        tags: [CommandTag.Organizing],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.ShownSpace is { } space) turn.TryCommit(new CollapseAllFolders(turn.Place.WorkspaceId, space.Id), announces: false);
        });

    #endregion
}
