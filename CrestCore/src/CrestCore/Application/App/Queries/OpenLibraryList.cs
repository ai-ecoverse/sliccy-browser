using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where the Library's list of downloads stands beside its button, as
/// `Facts` place it, the row nearest the button `NearestRowHeight` tall, and
/// over the button's pile of new files where `Piles`.
public sealed record OpenLibraryList(LayoutButtonListFacts Facts, double NearestRowHeight, bool Piles)
    : Query<LayoutLibraryListPlacement> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutLibraryListPlacement Answer(CrestApp app) =>
        new LayoutLibraryList(Facts, NearestRowHeight, Piles).Placed();

    #endregion
}
