using CrestCore.Application;

namespace CrestCore.Contracts;

/// What an intent changed. A change carries the resulting values, never an
/// instruction the caller has to work out again.
public abstract record Change {
    #region Actions - Sync

    /// The names of the sync records this change removed from `previous`,
    /// the session it replaced. A change that removes no Space, folder, tab,
    /// archived tab or history entry removes none.
    internal virtual IEnumerable<string> RemovedRecords(SessionState previous) => [];

    #endregion

    #region Actions - Prompts

    /// The prompt this change asks the person, which waits until a
    /// `PromptSettled` for it; a change that asks nothing asks none.
    internal virtual Guid? AskedPromptId => null;

    #endregion

    #region Actions - Queueing

    /// Joins `pending`, the changes the host has yet to drain, oldest first.
    /// A change whose newer copy says all an older one did overrides this, so
    /// the host hears it once.
    internal virtual void Join(List<Change> pending) => pending.Add(this);

    /// Does what follows from this change once it is queued, such as letting
    /// go of the pages it put away. Most changes lead to nothing more.
    internal virtual void Queued(CrestApp app) { }

    #endregion
}

/// The rule that refused an intent or a query.
public abstract record Rejection;

/// Settings the host hands the core once: when it creates it, or when an
/// engine binding registers. A configuration is not a message: it has no wire
/// tag and is read only where it is expected.
public abstract record Configuration;

/// How the host creates the core. `StorageDirectory` is where the core keeps
/// its library; null keeps everything in memory, as private browsing,
/// temporary workspaces, tests and previews need. `Platform` is the device
/// class the core answers for, whose defaults its rules apply, such as each
/// shortcut's default keys. `ImportNames` holds the names an import gives the
/// Spaces it names itself, in the person's language; a source missing there
/// names them in English. `Languages` are the languages the person reads, as
/// BCP 47 tags in their order of preference, which decide the regional filter
/// lists a device has on before the person chooses. `FilterResourcesUrl`
/// replaces where the content filter's scriptlet and redirect resources come
/// from, for an isolated launch that tests a copy not yet published.
/// `OpensSeveralWindows` says whether this very device can show more than one
/// window, which an iPhone can't and an iPad can.
public sealed record AppConfiguration(string? StorageDirectory, DevicePlatform Platform,
    IReadOnlyList<ImportSpaceNames>? ImportNames = null, IReadOnlyList<string>? Languages = null,
    string? FilterResourcesUrl = null, bool OpensSeveralWindows = true) : Configuration;
