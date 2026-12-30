namespace CrestCore.Contracts;

/// The localized words the Mac shows for this part of its extensions interface.
/// Members travel by index, so `All` is append-only.
public sealed class ExtensionCopyLabel {
    #region Static Variables

    public static readonly ExtensionCopyLabel Title = new(name: "title",
        text: "Install a Copy in Other Spaces");

    public static readonly ExtensionCopyLabel DataNote = new(name: "dataNote",
        text: "Each Space keeps its own extension data; existing data is not copied. Review the verified package and permissions before installing.");

    public static readonly ExtensionCopyLabel Review = new(name: "review",
        text: "Review Installation");

    public static readonly ExtensionCopyLabel Unavailable = new(name: "unavailable",
        text: "No other Spaces are available. Unlock a Space to include it; Spaces that already have this extension are excluded.");

    /// The Mac uses two integer placeholders; the contract supports two text slots.
    public static readonly ExtensionCopyLabel Selected = new(name: "selected",
        text: "%@ of %@ selected");

    public static readonly ExtensionCopyLabel SelectAll = new(name: "selectAll",
        text: "Select All");

    public static readonly ExtensionCopyLabel DeselectAll = new(name: "deselectAll",
        text: "Deselect All");

    /// Every label, in wire order.
    public static IReadOnlyList<ExtensionCopyLabel> All { get; } = [Title, DataNote, Review, Unavailable, Selected, SelectAll, DeselectAll];

    #endregion

    #region Variables

    /// The label's stable name.
    public string Name { get; }

    /// The Mac's English text and its String Catalog key.
    [Localized(AllowsFormat = true)]
    public string Text { get; }

    #endregion

    #region Constructors

    private ExtensionCopyLabel(string name, string text) {
        Name = name;
        Text = text;
    }

    #endregion

    #region Actions - Lookup

    /// The label whose stable name matches `name`, if there is one.
    public static ExtensionCopyLabel? Named(string? name) => All.FirstOrDefault(label => label.Name == name);

    #endregion
}
