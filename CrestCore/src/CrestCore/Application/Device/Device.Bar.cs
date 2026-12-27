using CrestCore.Contracts;

namespace CrestCore.Application;

/// How this device lays out its bar on a phone, or in a window as narrow as
/// one, which the device store keeps and never syncs.
internal sealed partial class Device {
    #region Variables

    /// The bar the store keeps: the person's own, the revision a reset left,
    /// or one a later build wrote. Null until the device first keeps one.
    private BarLayout? keptBar;

    /// The changes made to the bar while the app runs, which Undo takes back
    /// and Redo makes again.
    private readonly LayoutChangeHistory<BarLayout> barHistory = new();

    /// The bar windows show and what its history holds, as a platform
    /// starting asks for them.
    internal BarLayoutChanged BarChanged {
        get {
            lock (gate) return BarChange();
        }
    }

    #endregion

    #region Actions - Bar intents

    /// Runs one bar intent, publishing what it changed, on a platform whose
    /// bar a person arranges.
    public void Handle(BarLayoutIntent intent, CoreTurn turn) {
        if (Platform.ArrangesByTouch) intent.Apply(this, turn);
    }

    /// Makes `edit` to the bar windows show, on the screen `facts` describe,
    /// and keeps what it leaves as the person's, when the device holds
    /// `expected` and there is room for it. An edit that changes nothing
    /// keeps nothing.
    internal void ChangeBar(ChangeFeed changes, BarEdit edit, BarFacts? facts, long expected) {
        ArgumentNullException.ThrowIfNull(edit);
        lock (gate) {
            var shown = EditableBar(expected);
            var tried = edit.Tried(shown, facts);
            if (tried.IsFull) throw new Rejected(new BarIsFull());
            ReviseBar(changes, tried.Layout, shown);
        }
    }

    /// Keeps `preset`'s bar as the person's, on the edge theirs is on, when
    /// the device holds `expected`.
    internal void ApplyBarPreset(ChangeFeed changes, BarPreset preset, long expected) {
        ArgumentNullException.ThrowIfNull(preset);
        lock (gate) {
            var shown = EditableBar(expected);
            ReviseBar(changes, preset.Layout(shown.Edge, shown.Revision), shown);
        }
    }

    /// Takes back the last change to the bar, when the device holds
    /// `expected`: the person's own as it stood, or Crest's where they had
    /// changed nothing.
    internal void UndoBar(ChangeFeed changes, long expected) {
        lock (gate) {
            var shown = EditableBar(expected);
            if (barHistory.Undo(shown) is { } previous) KeepBar(changes, previous, shown);
        }
    }

    /// Makes the last change Undo took back again, when the device holds
    /// `expected`.
    internal void RedoBar(ChangeFeed changes, long expected) {
        lock (gate) {
            var shown = EditableBar(expected);
            if (barHistory.Redo(shown) is { } next) KeepBar(changes, next, shown);
        }
    }

    /// Every starting bar on the edge the person's is on, as the screen
    /// `facts` describe shows it, and which theirs already is.
    internal BarPresetOffers OfferedBarPresets(BarFacts facts) {
        ArgumentNullException.ThrowIfNull(facts);
        lock (gate) {
            var shown = ShownBar();
            return new([.. BarPreset.All.Select(preset => {
                var layout = preset.Layout(shown.Edge, shown.Revision);
                return new BarPresetOffer(preset, layout, new BarFit(layout, facts).Fitted,
                    IsCurrent: layout.ArrangesAlike(shown, countsColumn: facts.ColumnRoom > 0));
            })]);
        }
    }

    #endregion

    #region Actions - Bar support

    /// The bar windows show. The caller holds the device lock.
    private BarLayout ShownBar() => keptBar ?? BarLayout.Untouched(revision: 0);

    /// The shown bar, which `expected` must name and this build may change.
    /// The caller holds the device lock.
    private BarLayout EditableBar(long expected) {
        var shown = ShownBar();
        if (shown.IsReadOnly || shown.Revision >= DeviceLayout.MaximumRevision) throw new Rejected(new LayoutReadOnly());
        if (shown.Revision != expected) throw new Rejected(new LayoutOutdated(shown.Revision));
        return shown;
    }

    /// Keeps `candidate` as the person's bar in place of `shown`, as a change
    /// Undo takes back, when anything in it stands elsewhere. The caller holds
    /// the device lock.
    private void ReviseBar(ChangeFeed changes, BarLayout candidate, BarLayout shown) {
        if (candidate.Edge == shown.Edge && candidate.ArrangesAlike(shown, countsColumn: true)) return;
        barHistory.Record(shown);
        KeepBar(changes, candidate with { IsCustomized = true }, shown);
    }

    /// Keeps `bar` in place of `shown`, at the next revision, and publishes
    /// it. The caller holds the device lock.
    private void KeepBar(ChangeFeed changes, BarLayout bar, BarLayout shown) {
        keptBar = bar with { Revision = shown.Revision + 1 };
        storage?.EnqueueDevice(Records());
        changes.Publish(BarChange());
    }

    /// The bar windows show and what its history holds. The caller holds the
    /// device lock.
    private BarLayoutChanged BarChange() {
        var shown = ShownBar();
        return new(shown, new(barHistory.CanUndo, barHistory.CanRedo, CanReset: shown.IsCustomized));
    }

    #endregion
}
