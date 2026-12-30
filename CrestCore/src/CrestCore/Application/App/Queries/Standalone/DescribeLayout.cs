using CrestCore.Application;

namespace CrestCore.Contracts;

/// What `Layout` says of its own pieces whatever window draws it: which side
/// is the sidebar, which pieces no row folds away, which a row's More menu
/// offers once folded, which bars always show, whether the open tabs stand
/// under the Space's title, and what of it a window draws.
public sealed record DescribeLayout(DeviceLayout Layout) : StandaloneQuery<LayoutDescription> {
    #region Actions - Answering

    internal override LayoutDescription Answer(StandaloneContext context) =>
        new(Layout.Sidebar?.Edge, [.. Layout.Pieces().Where(Layout.KeepsInView).Select(piece => piece.Id)],
            [.. Layout.Pieces().Where(piece => piece.Component.OffersMenuRow).Select(piece => piece.Id)],
            [.. LayoutEdge.All.Where(Layout.KeepsShown)], Layout.ShowsSpaceTitle, Layout.InWindow() is var shown && !ReferenceEquals(shown, Layout) ? shown : null);

    #endregion
}
