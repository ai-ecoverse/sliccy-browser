namespace CrestCore.Contracts;

/// A change to the colors of a fill being edited, applied by <see cref="EditedFillDraft"/>. Each case
/// owns its rule, and one that cannot apply leaves the draft as it is.
[ContractUnion]
public abstract record FillEdit {
    #region Abstract Methods

    /// `draft`, which has a stop for every color, with this edit applied.
    internal abstract FillDraft Edited(FillDraft draft);

    #endregion
}
