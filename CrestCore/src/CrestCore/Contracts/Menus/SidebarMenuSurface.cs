namespace CrestCore.Contracts;

/// What the surface that shows a sidebar menu can do for its rows, which only
/// the platform knows. A surface that says nothing picks items for the
/// sidebar's selection where the platform's menus select. One that
/// `PicksByTapping` picks them in a mode of its own, which a menu's Select
/// starts. One that `OpensTabs` keeps the rows that open one enabled; the Mac's
/// Space manager doesn't, since a new tab would leave it. One that
/// `CustomizesLayout` stands in the window's layout, whose menus offer the
/// layout editor; a card of the Space manager stands in none.
public sealed record SidebarMenuSurface(bool SelectsItems = true, bool PicksByTapping = false, bool OpensTabs = true,
    bool CustomizesLayout = true) {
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
