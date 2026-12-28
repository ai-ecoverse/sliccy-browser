using CrestCore.Application;

namespace CrestCore.Contracts;

/// The engine could not create the page.
public sealed record PageCreationFailed(Guid PageId) : PageEvent(PageId) {
    #region Actions - Pages

    internal override void Apply(Pages pages, Page page, CoreTurn turn) {
        if (!pages.Enter(page, PagePhase.Failed, turn.Changes)) return;
        if (page.HasQuickWindowFrame) new ReleasePage(page.Id, KeepsState: false).Apply(pages, turn);
    }

    #endregion
}
