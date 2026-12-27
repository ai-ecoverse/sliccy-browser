namespace CrestCore.Application;

/// A length across a window, and how much it grows for each point the window
/// widens and for each point its sidebar does. A plain number is one that
/// stays as it is.
internal readonly record struct LayoutLength(double Value, double ByWindow = 0, double BySidebar = 0) {
    #region Actions - Converting

    public static implicit operator LayoutLength(double value) => new(value);

    public static implicit operator double(LayoutLength length) => length.Value;

    #endregion

    #region Actions - Measuring

    public static LayoutLength operator +(LayoutLength one, LayoutLength other) =>
        new(one.Value + other.Value, one.ByWindow + other.ByWindow, one.BySidebar + other.BySidebar);

    public static LayoutLength operator -(LayoutLength one, LayoutLength other) =>
        new(one.Value - other.Value, one.ByWindow - other.ByWindow, one.BySidebar - other.BySidebar);

    #endregion
}
