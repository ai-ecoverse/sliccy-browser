namespace CrestCore.Contracts;

/// Everything the core handed its session file up to file revision `Revision`
/// is on disk: the stored session's edits and this device's saved windows.
public sealed record Saved(long Revision) : Change {
    #region Actions - Queueing

    /// Two saves in a row wait as one, the newer, even when a writer on
    /// another thread announces the older one last.
    internal override void Join(List<Change> pending) {
        if (pending is not [.., Saved waiting]) base.Join(pending);
        else if (Revision > waiting.Revision) pending[^1] = this;
    }

    #endregion
}
