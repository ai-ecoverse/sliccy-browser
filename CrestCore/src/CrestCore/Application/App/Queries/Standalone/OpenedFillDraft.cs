using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Fill` as a color popover opens on it, ready for <see cref="EditedFillDraft"/>. It reads no state, so
/// a host may ask it without an app.
public sealed record OpenedFillDraft(ColorFill Fill) : StandaloneQuery<FillDraft> {
    #region Actions - Answering

    internal override FillDraft Answer(StandaloneContext context) => FillDraft.Opened(Fill);

    #endregion
}
