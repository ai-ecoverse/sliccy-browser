using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Items` down a side `Width` wide, or down a rail where `InRail`, in
/// blocks: rows, and lines of pieces side by side over its columns, each as
/// tall as its components stand there, where `Facts` say what the platform
/// knows of them.
public sealed record PlaceSideBlocks(IReadOnlyList<LayoutItem> Items, double Width, bool InRail, LayoutColumnFacts Facts)
    : Query<LayoutColumnBlocks> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override LayoutColumnBlocks Answer(CrestApp app) =>
        new LayoutSideColumn(Items, app.Device.Platform.LayoutSizes.Columns(Facts.ColumnGap).Across(Width).Count, InRail).Blocks(Facts);

    #endregion
}
