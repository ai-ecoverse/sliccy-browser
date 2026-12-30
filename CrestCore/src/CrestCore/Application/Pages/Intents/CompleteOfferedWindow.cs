using CrestCore.Application;

namespace CrestCore.Contracts;

/// The frame that claimed the popup now holds its page in the engine, and
/// shows what the page asks from then on.
public sealed record CompleteOfferedWindow(Guid PageId, Guid ShellWindowId) : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        var page = pages.Known(PageId);
        if (page.WindowHandoff?.Complete(ShellWindowId) != true || page.QuickWindowFrameId == ShellWindowId) return;
        page.QuickWindowFrameId = ShellWindowId;
        turn.Changes.Publish(new PageChanged(page.State));
    }

    #endregion
}
