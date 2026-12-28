using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Draft` with `Edit` applied, as a color popover asks while a person edits a fill's colors. The
/// platform holds the draft and hands its fill to the Space when it is ready. It reads no state, so a
/// host may ask it without an app.
public sealed record EditedFillDraft(FillDraft Draft, FillEdit Edit) : StandaloneQuery<FillDraft> {
    #region Actions - Answering

    internal override FillDraft Answer(StandaloneContext context) => Edit.Edited(Draft.Keyed);

    #endregion
}
