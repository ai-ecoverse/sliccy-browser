using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// The question and the window it belongs to, or none while no window over
/// the file's Space is open. The button that answers Escape keeps the file
/// from being saved, and the other saves it; neither sends anything.
public sealed record SavedFileQuestion(Guid? WindowId, PromptDisplay Display);

#endregion

/// The question whether to save a dangerous file the person asked a page's own
/// controls for, such as a PDF's toolbar, in the Space `SpaceName` names of
/// `ProfileId`. The platform holds the file, so no download waits for it; it
/// reads as a dangerous download's question does.
public sealed record SavedFileApproval(Guid ProfileId, string SpaceName, DownloadRiskAssessment Assessment, string? SourceHost)
    : Query<SavedFileQuestion> {
    #region Actions - Answering

    internal override SavedFileQuestion Answer(CrestApp app) {
        var owner = app.EngineDownloads.ProfileOwner(ProfileId);
        var context = new PromptContext(Guid.Empty, owner ?? PromptOwner.None, SpaceName, Address: null, app.Device.Platform);
        return new(owner?.WindowId, DownloadApprovalSurface.Proceeding.Display(Assessment.SanitizedFilename, Assessment.Reasons,
            warning: null, SourceHost, context, approving: new PromptDismissMove(), declining: new PromptDismissMove()));
    }

    #endregion
}
