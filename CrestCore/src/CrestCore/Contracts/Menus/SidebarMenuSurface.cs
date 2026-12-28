namespace CrestCore.Contracts;

/// What the surface that shows a sidebar menu can do for its rows, which only
/// the platform knows. A surface that says nothing picks items for the
/// sidebar's selection where the platform's menus select. One that
/// `PicksByTapping` picks them in a mode of its own, which a menu's Select
/// starts.
public sealed record SidebarMenuSurface(bool SelectsItems = true, bool PicksByTapping = false) {
    #region Static Variables

    /// A surface that does everything, as a row or a choice that names none.
    internal static readonly SidebarMenuSurface Full = new();

    #endregion

    #region Variables

    /// Whether its menus add items to the sidebar's selection, one or all.
    internal bool AddsToSelection => SelectsItems && !PicksByTapping;

    /// Whether its menus start picking by tapping, from the item they are of.
    internal bool StartsPicking => SelectsItems && PicksByTapping;

    #endregion
}
