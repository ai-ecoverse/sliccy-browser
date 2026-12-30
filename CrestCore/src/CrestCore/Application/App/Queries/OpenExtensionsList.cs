using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the Extensions list stands once grown out of its button, as `Facts`
/// place it, its rows `ContentHeight` tall in all, and the title in its
/// header.
public sealed record OpenExtensionsList(LayoutButtonListFacts Facts, double ContentHeight) : Query<LayoutExtensionsListPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutExtensionsListPlacement Answer(CrestApp app) => new LayoutExtensionsList(Facts, ContentHeight).Placed();

    #endregion
}
