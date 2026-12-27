using CrestCore.Application;

namespace CrestCore.Contracts;

/// The columns a side `Width` wide holds, `Gap` apart, which a platform
/// stands pieces on. Every drawing of a side asks, so it needs no app.
public sealed record MeasureColumns(double Width, double Gap) : StandaloneQuery<LayoutGrid> {
    #region Actions - Answering

    internal override LayoutGrid Answer(StandaloneContext context) => LayoutSizes.Pointer.Columns(Gap).Across(Width);

    #endregion
}
