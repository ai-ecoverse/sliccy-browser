namespace CrestCore.Contracts;

/// A page moved to another owner, or its engine created, failed or closed it.
public sealed record PageChanged(PageState Page) : Change {
    #region Actions - Queueing

    /// A page's newer state replaces its undrained older one, so a page that
    /// changes many times between drains arrives once, where its latest change
    /// falls.
    internal override void Join(List<Change> pending) {
        pending.RemoveAll(waiting => waiting is PageChanged older && older.Page.Id == Page.Id);
        base.Join(pending);
    }

    #endregion
}
