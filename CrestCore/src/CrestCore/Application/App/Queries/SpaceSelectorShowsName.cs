using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether the Space Selector's field, standing `Width` wide in `Form`,
/// shows the Space's name beside its crest.
public sealed record SpaceSelectorShowsName(LayoutForm Form, double Width) : Query<bool> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override bool Answer(CrestApp app) => LayoutSpaceSelector.ShowsName(Form, Width);

    #endregion
}
