using CrestCore.Application;

namespace CrestCore.Contracts;

/// A request to erase what the engines keep for a profile, which the core asks
/// of every registered engine, started or not. It ends with `DataDeleted`.
public abstract record DataDeletionIntent(Guid RequestId) : TurnIntent {
    #region Abstract Methods

    /// Asks every registered engine for its part of the deletion, handing it
    /// to `turn`. A deletion no engine is asked about ends at once.
    internal abstract void Apply(DataDeletions deletions, CoreTurn turn);

    #endregion

    #region Actions - Access

    /// What refuses the deletion before any engine is asked, as one that would
    /// erase a locked Space's data, or null for one no lock guards.
    internal virtual Rejection? Refusal(Device device) => null;

    /// Throws what refuses the deletion.
    internal void Guard(Device device) {
        if (Refusal(device) is { } refusal) throw new Rejected(refusal);
    }

    #endregion

    #region Actions - Routing

    internal sealed override void Run(CoreTurn turn) {
        Guard(turn.App.Device);
        turn.App.DataDeletions.Handle(this, turn);
    }

    #endregion
}
