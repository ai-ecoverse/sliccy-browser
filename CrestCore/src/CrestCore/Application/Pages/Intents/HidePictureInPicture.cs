using CrestCore.Application;

namespace CrestCore.Contracts;

/// The person hid the floating Picture in Picture window while keeping playback
/// running in its tab.
public sealed record HidePictureInPicture(Guid PageId) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        var page = pages.Known(PageId);
        if (!page.ShowsPictureInPicture) return;
        turn.Issue(page.Engine, new ExitPictureInPicture(page.Id));
    }

    #endregion
}
