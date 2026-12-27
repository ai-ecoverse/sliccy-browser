using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Where among the open tabs a tab the person opens goes: at the top, just
/// under New Tab, at the bottom, or after the current tab, the one it was
/// opened from. New tabs and links each have one, `AppPreferences`'
/// `NewTabPosition` and `LinkTabPosition`. The stored preferences spell a
/// position as its `Name`, so a name never changes. A position travels as its
/// index in `All`, so `All` is append-only.
public sealed class NewTabPosition {
    #region Static Variables

    public static readonly NewTabPosition Top = new(name: "top", title: "Top", insertionIndex: null);

    public static readonly NewTabPosition AfterCurrent = new(name: "afterCurrent", title: "After current tab",
        insertionIndex: null, placesAfterCurrent: true);

    public static readonly NewTabPosition Bottom = new(name: "bottom", title: "Bottom", insertionIndex: int.MaxValue);

    public static IReadOnlyList<NewTabPosition> All { get; } = [Top, Bottom, AfterCurrent];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the tab settings call the position.
    [Localized]
    public string Title { get; }

    /// Whether a tab at this position goes after the one it was opened from
    /// rather than to an end of the list.
    internal bool PlacesAfterCurrent { get; }

    /// Which end of the open tabs this position is, as
    /// `BrowserTabCollection.InsertTab` takes it: null for the top of its
    /// section, where a new tab goes, and past its end, which the section
    /// holds to its last place.
    private readonly int? insertionIndex;

    #endregion

    #region Constructors

    private NewTabPosition(string name, string title, int? insertionIndex, bool placesAfterCurrent = false) {
        Name = name;
        Title = title;
        this.insertionIndex = insertionIndex;
        PlacesAfterCurrent = placesAfterCurrent;
    }

    #endregion

    #region Actions - Placing

    /// Where this position puts a tab in `tabs`: at its end of the list, or
    /// after `current` and those of `behind`, the tabs opened behind it, as
    /// `BrowserTabCollection.InsertionIndexAfter` finds it. With no current
    /// tab it is the top.
    internal int? InsertionIndex(BrowserTabCollection tabs, Guid? current, IReadOnlySet<Guid>? behind = null) =>
        !PlacesAfterCurrent ? insertionIndex : current is { } tab ? tabs.InsertionIndexAfter(tab, behind) : null;

    #endregion

    #region Actions - Lookup

    public static NewTabPosition? Named(string? name) => All.FirstOrDefault(position => position.Name == name);

    #endregion
}
