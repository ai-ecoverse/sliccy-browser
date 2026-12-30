using CrestCore.Contracts;

namespace CrestCore.Application;

/// What describing a waiting question reads: the prompt, who it belongs to,
/// the name of its Space, the address of the page that asked it as the page
/// showed it then, the platform it is shown on, and whether the platform may
/// answer it outside the window it belongs to.
internal sealed record PromptContext(Guid PromptId, PromptOwner Owner, string SpaceName, string? Address, DevicePlatform Platform,
    bool AnswersAnywhere = false) {
    #region Variables

    /// The name of the question's Space, as the person wrote it.
    public PromptText Space => new PromptLiteralText(SpaceName);

    #endregion

    #region Actions - Access

    /// What describing the prompt `promptId`, which `owner` holds, reads
    /// wherever its window is: its Space's name even while no window shows it.
    internal static PromptContext Of(Device device, Guid promptId, PromptOwner? owner, string? address) =>
        new(promptId, owner ?? PromptOwner.None,
            owner is null ? "" : device.Attached(owner.WorkspaceId)?.Current.ViewedSpace(owner.SpaceId)?.Settings.Name ?? "", address,
            device.Platform, AnswersAnywhere: true);

    /// The Space the prompt can describe, even when its page outlives the window.
    internal static SpaceState? AccessibleSpace(Device device, Guid workspaceId, Guid spaceId) =>
        device.Attached(workspaceId) is { } workspace && !workspace.IsDeleting(spaceId)
            && workspace.Current.ViewedSpace(spaceId) is { } space && !workspace.IsLocked(space)
            ? space : null;

    #endregion

    #region Actions - Moves

    /// Sends `answer` from the question's window, which the core refuses from
    /// any other, or as it is where the question shows wherever its page is.
    public PromptMove Answering(PromptIntent answer) =>
        new PromptCommitMove(AnswersAnywhere ? answer : new AnswerWindowPrompt(Owner.WindowId, answer));

    #endregion
}
