using System.Text.Json.Nodes;

using CrestCore.Contracts;

using Key = CrestCore.Application.BrowserDataFile.Key;

namespace CrestCore.Application;

/// A folder as a Crest browser-data file keeps it. A file from before
/// folders had a place, a color or a collapsed state reads as a saved,
/// expanded folder in the default color, and one without a group mark as a
/// folder.
internal sealed record BrowserDataFolder(Guid Id, TabPlacement Location, string Title, string Symbol, BrandColor Color,
    Guid? ParentId, bool IsCollapsed, Guid? OrderAnchorTabId, bool IsGroup = false) {
    #region Actions - Reading

    public static BrowserDataFolder Read(BrowserDataValue value) {
        var location = value.OptionalText(Key.Location) is { } spelling
            ? TabPlacement.Named(spelling) is { HoldsFolders: true } holder ? holder : throw BrowserDataValue.Invalid()
            : TabPlacement.Saved;
        return new(value.Identity(Key.Id), location, value.Text(Key.Title), value.Text(Key.Symbol),
            value.OptionalColor(Key.Color) ?? FolderState.DefaultColor, value.OptionalIdentity(Key.ParentId),
            value.OptionalFlag(Key.IsCollapsed) ?? false, value.OptionalIdentity(Key.OrderAnchorTabId), value.OptionalFlag(Key.IsGroup) ?? false);
    }

    /// The folder a Space keeps, with its new identity and parent. Throws
    /// `ArchiveInvalid` for a title or symbol a Space would not keep.
    public FolderState Materialize(Guid id, Guid? parentId) {
        if (!ImportText.IsKept(Title, FolderState.MaximumTitleLength) || !ImportText.IsKept(Symbol, ImportText.MaximumSymbol))
            throw BrowserDataValue.Invalid();
        return new(id, Location, Title, Symbol, Color, parentId, IsCollapsed, CollapseModifiedAt: null, OrderAnchorTabId, IsGroup);
    }

    #endregion

    #region Actions - Writing

    public static BrowserDataFolder From(FolderState folder) {
        ArgumentNullException.ThrowIfNull(folder);
        return new(folder.Id, folder.Location, folder.Title, folder.DisplaySymbol, folder.DisplayColor, folder.ParentId,
            folder.IsCollapsed, folder.OrderAnchorTabId, folder.IsGroup);
    }

    public JsonObject Write() {
        var value = new JsonObject {
            [Key.Id] = BrowserDataFile.Identity(Id),
            [Key.Location] = Location.Name,
            [Key.Title] = Title,
            [Key.Symbol] = Symbol,
            [Key.Color] = BrowserDataFile.Color(Color)
        };
        if (ParentId is { } parent) value[Key.ParentId] = BrowserDataFile.Identity(parent);
        value[Key.IsCollapsed] = IsCollapsed;
        if (OrderAnchorTabId is { } anchor) value[Key.OrderAnchorTabId] = BrowserDataFile.Identity(anchor);
        if (IsGroup) value[Key.IsGroup] = true;
        return value;
    }

    #endregion
}
