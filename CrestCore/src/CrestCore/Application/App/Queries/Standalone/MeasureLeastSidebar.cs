using CrestCore.Application;

namespace CrestCore.Contracts;

/// The narrowest a window keeps any sidebar, its columns `Gap` apart,
/// whatever its layout holds.
public sealed record MeasureLeastSidebar(double Gap) : StandaloneQuery<double> {
    #region Actions - Answering

    internal override double Answer(StandaloneContext context) => LayoutSizes.Pointer.Columns(Gap).Floor(LayoutGrid.LeastSidebarCount);

    #endregion
}
