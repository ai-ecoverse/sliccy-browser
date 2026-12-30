namespace CrestCore.Application;

/// The filter Chromium's engines check each request against, and that answers
/// what a document hides on every engine.
internal sealed class EngineFilterOutput(Lock gate, FilterCopies copies, FilterFolder folder, FilterWorkers workers,
    IReadOnlySet<string> conditions) : CompiledFilterOutput(gate, copies, folder, workers, conditions) {
    #region Variables

    /// The slot an engine that checks each request itself checks against,
    /// made when one first asks for it.
    private ContentFilterSlot? slot;

    #endregion

    #region Actions - Slot

    /// The address of the slot, with the filter in force in it. The slot lives
    /// as long as the core.
    internal nint SlotAddress() {
        lock (Gate) {
            if (slot is null) {
                slot = new ContentFilterSlot();
                // The filter compiled before an engine asked goes in at once.
                slot.Install(InForce);
            }
            return slot.Address;
        }
    }

    #endregion

    #region Actions - Making

    protected override IReadOnlyList<FilterInput>? Inputs(FilterPreferences chosen) => Copies.PinnedResources is { } resources
        ? [.. Copies.Subscribed(chosen), resources] : Copies.Subscribed(chosen);

    /// A filter compiled without resources whose text was gone counts too.
    protected override bool IsWanted(string key, FilterPreferences chosen) =>
        base.IsWanted(key, chosen) || key == KeyOf(Copies.Subscribed(chosen));

    protected override (string Key, ContentFilter? Made) Make(string key, IReadOnlyList<FilterInput> inputs, string customFilters) {
        string? resources = null;
        if (inputs.Any(input => input.Name == FilterCopies.ResourcesName)) {
            resources = Folder.Text(FilterCopies.ResourcesName);
            inputs = [.. inputs.Where(input => input.Name != FilterCopies.ResourcesName)];
            // What the folder holds must still be the pinned bytes. Without
            // them the filter is kept under a key that does not name them, so
            // it compiles again once they arrive.
            if (resources is null || !Copies.IsPinned(FilterCopies.Digest(resources))) {
                resources = null;
                key = KeyOf(inputs);
            }
        }
        if (Folder.Engine(key, resources, isProtected: false) is { } saved) return (key, saved);
        // Crest's own baseline and the catalog's lists may run the
        // scriptlets uBlock keeps for trusted lists; the lists the
        // person added and their own filters may not.
        var chosen = new List<string> { BaselineRules };
        var added = new List<string>();
        foreach (var (name, _) in inputs)
            if (RulesOf(name, customFilters) is { } rules) (FilterCopies.IsCatalog(name) ? chosen : added).Add(rules);
        var made = ContentFilter.Compile(chosen, added, resources);
        try {
            Folder.KeepEngine(key, made, isProtected: false);
        } catch {
            made.Dispose();
            throw;
        }
        return (key, made);
    }

    #endregion

    #region Actions - Putting in force

    protected override void PutInForce(string key, ContentFilter made) {
        slot?.Install(made);
        base.PutInForce(key, made);
    }

    #endregion
}
