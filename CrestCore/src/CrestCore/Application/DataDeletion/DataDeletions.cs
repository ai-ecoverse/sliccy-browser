using CrestCore.Contracts;

namespace CrestCore.Application;

/// Erases what the engines keep for a profile: all of it, some sites', or what
/// changed in a time range. Every registered engine is asked, whether or not
/// it has started or shows any page, since a profile's store outlives the run
/// that filled it. A deletion ends with `DataDeleted` once each engine asked
/// has answered, deleted only when every one of them erased everything. A
/// profile whose data this run erased may finish its Space's deletion; a
/// relaunch erases it again before that deletion finishes. Nothing here is
/// saved.
internal sealed class DataDeletions(Engines engines) {
    #region Types

    /// One deletion, until every engine asked has answered.
    internal sealed class Deletion(Guid requestId, Guid? profileId) {
        public Guid RequestId { get; } = requestId;
        /// The profile whose data this erases in full, if it does.
        public Guid? ProfileId { get; } = profileId;
        /// The erasures still out, each with the engine it went to.
        public Dictionary<Guid, Engine> Waiting { get; } = [];
        public bool Erased { get; set; } = true;
        /// What the one who asked publishes once it ends, told whether it
        /// erased everything.
        public Func<bool, IEnumerable<Change>>? Ending { get; set; }
    }

    #endregion

    #region Variables

    private readonly Dictionary<Guid, Deletion> byErasure = [];
    /// The profiles whose data this run erased in full.
    private readonly HashSet<Guid> erasedProfiles = [];

    /// Each erasure an engine has yet to answer, with its deletion.
    internal Dictionary<Guid, Deletion> ByErasure => byErasure;

    /// The profiles whose data this run erased in full.
    internal HashSet<Guid> ErasedProfiles => erasedProfiles;

    #endregion

    #region Actions - Intents

    /// Runs one data deletion intent, handing each engine its part.
    public void Handle(DataDeletionIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    /// Asks every registered engine for its part of `deletion`.
    internal void Start(Deletion deletion, Func<Guid, EngineCommand> erasing, CoreTurn turn) {
        foreach (var engine in engines.All) {
            var erasure = turn.Ids.Next();
            deletion.Waiting[erasure] = engine;
            byErasure[erasure] = deletion;
            turn.Issue(engine, erasing(erasure));
        }
        if (deletion.Waiting.Count == 0) Finish(deletion, turn.Changes);
    }

    #endregion

    #region Actions - Reports

    internal void Finish(Deletion deletion, ChangeFeed changes) {
        if (deletion.Erased && deletion.ProfileId is { } profile) erasedProfiles.Add(profile);
        changes.Publish(new DataDeleted(deletion.RequestId, deletion.Erased));
        foreach (var change in deletion.Ending?.Invoke(deletion.Erased) ?? []) changes.Publish(change);
    }

    /// Publishes what `ending` answers once the deletion `requestId` that is
    /// under way ends, given whether it erased everything.
    internal void AnnounceOnceEnded(Guid requestId, Func<bool, IEnumerable<Change>> ending) {
        if (byErasure.Values.FirstOrDefault(deletion => deletion.RequestId == requestId) is { } waiting) waiting.Ending = ending;
    }

    #endregion

    #region Actions - Queries

    /// Whether this run erased profile `profileId`'s data on every engine.
    public bool Erased(Guid profileId) => erasedProfiles.Contains(profileId);

    /// Whether the engines are erasing profile `profileId`'s data now, which
    /// a quit would interrupt. A Space deletion that is not erasing waits for
    /// nothing: it finishes, or a later attempt or launch erases it again.
    public bool Erasing(Guid profileId) => byErasure.Values.Any(deletion => deletion.ProfileId == profileId);

    #endregion
}
