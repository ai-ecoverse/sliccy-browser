namespace CrestCore.Application;

/// A filter compiled from the lists in force that answers from any thread. A
/// newer one frees it only once the last reader is done with it.
internal abstract class CompiledFilterOutput(Lock gate, FilterCopies copies, FilterFolder folder, FilterWorkers workers,
    IReadOnlySet<string> conditions) : FilterOutput<ContentFilter>(gate, copies, folder, workers, conditions) {
    #region Variables

    /// How many readers use the filter outside the lock, and the filters
    /// replaced while any did.
    private int readers;
    private readonly List<ContentFilter> retired = [];

    protected override string KeyPrefix => "engine:";

    #endregion

    #region Actions - Reading

    /// What `use` answers from the filter in force, or from null before one is.
    internal TAnswer Read<TAnswer>(Func<ContentFilter?, TAnswer> use) {
        ContentFilter? current;
        lock (Gate) {
            current = InForce;
            readers++;
        }
        try {
            return use(current);
        } finally {
            lock (Gate) {
                if (--readers == 0) {
                    foreach (var filter in retired) filter.Dispose();
                    retired.Clear();
                }
            }
        }
    }

    #endregion

    #region Actions - Putting in force

    protected override void PutInForce(string key, ContentFilter made) {
        Retire();
        base.PutInForce(key, made);
    }

    protected void Retire() {
        if (InForce is not { } filter) return;
        if (readers == 0) filter.Dispose();
        else retired.Add(filter);
    }

    protected override void Discard(ContentFilter made) => made.Dispose();

    #endregion
}
