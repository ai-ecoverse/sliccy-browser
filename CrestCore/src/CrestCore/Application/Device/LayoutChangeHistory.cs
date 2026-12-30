namespace CrestCore.Application;

/// The changes made to one of the device's layouts while the app runs, which
/// Undo takes back and Redo makes again: each how the layout stood before it,
/// the latest last. A new change clears what was taken back. It lasts while
/// the app runs and is never saved.
internal class LayoutChangeHistory<TStep> where TStep : class {
    #region Static Variables

    /// How many changes Undo goes back through.
    private const int Limit = 50;

    #endregion

    #region Variables

    /// How the layout stood before each change, the latest last.
    private readonly List<TStep> undoable = [];

    /// How the layout stood before each Undo, the latest last.
    private readonly List<TStep> redoable = [];

    /// Whether it holds a change to take back, and one to make again.
    internal bool CanUndo => undoable.Count > 0;
    internal bool CanRedo => redoable.Count > 0;

    #endregion

    #region Actions - Recording

    /// Notes a change made over `before`.
    internal void Record(TStep before) {
        undoable.Add(before);
        if (undoable.Count > Limit) undoable.RemoveAt(0);
        redoable.Clear();
    }

    /// How Undo puts the layout back in place of `shown`, which Redo then
    /// makes again, or null when there is nothing to take back.
    internal TStep? Undo(TStep shown) => Moved(undoable, redoable, shown);

    /// How Redo puts the layout back in place of `shown`, which Undo then
    /// takes back again, or null when there is nothing to make again.
    internal TStep? Redo(TStep shown) => Moved(redoable, undoable, shown);

    /// Has every step, taken back or not, stand as `revise` leaves it, for a
    /// change made outside the history that each of them follows.
    protected void Revise(Func<TStep, TStep> revise) {
        foreach (var steps in new[] { undoable, redoable })
            for (var index = 0; index < steps.Count; index++) steps[index] = revise(steps[index]);
    }

    private TStep? Moved(List<TStep> from, List<TStep> to, TStep shown) {
        if (from.Count == 0) return null;
        var step = from[^1];
        from.RemoveAt(from.Count - 1);
        to.Add(Answer(step, shown));
        return step;
    }

    /// The step that takes back putting `step` in place of `shown`.
    protected virtual TStep Answer(TStep step, TStep shown) => shown;

    #endregion
}
