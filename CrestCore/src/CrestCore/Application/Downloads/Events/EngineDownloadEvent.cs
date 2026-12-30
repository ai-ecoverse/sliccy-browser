using CrestCore.Application;

namespace CrestCore.Contracts;

/// A download the engine runs, which the core records in its download ledger.
public abstract record EngineDownloadEvent(EngineDownload Download) : EngineEvent {
    #region Abstract Methods

    /// Applies what `engine` reported about the download to the ledger,
    /// publishing what it changed and handing the engine commands it causes
    /// to the turn.
    internal abstract void Apply(EngineDownloads engineDownloads, Engine engine, CoreTurn turn);

    #endregion

    #region Actions - Routing

    /// A quit waiting on the downloads may go once the report leaves none live.
    internal sealed override void Run(CoreTurn turn, Engine engine) {
        turn.App.EngineDownloads.Report(this, engine, turn);
        turn.App.ClosePreparations.DownloadsChanged(turn);
    }

    #endregion
}
