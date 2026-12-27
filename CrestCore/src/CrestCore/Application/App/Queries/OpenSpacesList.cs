using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the Space Selector's list of `Spaces` Spaces stands once grown out
/// of its control, as `Facts` place it.
public sealed record OpenSpacesList(LayoutButtonListFacts Facts, int Spaces) : Query<LayoutSpacesListPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutSpacesListPlacement Answer(CrestApp app) => new LayoutSpacesList(Facts, Spaces).Placed();

    #endregion
}
