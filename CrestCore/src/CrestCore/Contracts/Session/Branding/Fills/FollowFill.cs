namespace CrestCore.Contracts;

/// Takes `Fill`, which changed outside the draft, as when the look is undone while its popover is open.
/// As many colors keep their stops. A different number are all new ones, and the person's.
public sealed record FollowFill(ColorFill Fill) : FillEdit {
    #region Actions - Applying

    internal override FillDraft Edited(FillDraft draft) => (draft with { Fill = Fill, Shape = null }).Keyed;

    #endregion
}
