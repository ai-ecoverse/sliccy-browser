using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

using Key = CrestCore.Application.BrowserDataFile.Key;

namespace CrestCore.Application;

/// A tab as a Crest browser-data file keeps it: identities as the file spells
/// them, which an import replaces, and addresses spelled as an import keeps
/// them. A tab imported from another browser also brings the name the person
/// gave it there, as a rename made at `TitleModifiedAt`; a file keeps none.
internal sealed record BrowserDataTab(Guid Id, string Title, NativeTabContent? NativeContent, string? Url, string? SavedUrl,
    string Symbol, TabPlacement Placement, Guid? FolderId, Guid? SplitGroupId, DateTimeOffset LastActivatedAt,
    string? CustomTitle = null, DateTimeOffset? TitleModifiedAt = null) {
    #region Static Variables

    /// What a tab showing neither a page nor a native view is called and shows.
    private const string StartPageTitle = "Start Page";
    private const string StartPageSymbol = "flag.fill";

    /// The longest kind of native view a file names.
    private const int MaximumNativeKind = 128;

    #endregion

    #region Actions - Reading

    public static BrowserDataTab Read(BrowserDataValue value) {
        var native = value.OptionalNested(Key.NativeContent) is { } content
            ? new NativeTabContent(content.Text(Key.Kind), content.OptionalIdentity(Key.ResourceId)) : null;
        var placement = TabPlacement.Named(value.Text(Key.Placement)) ?? throw BrowserDataValue.Invalid();
        return new(value.Identity(Key.Id), value.Text(Key.Title), native, value.OptionalText(Key.Url), value.OptionalText(Key.SavedUrl),
            value.Text(Key.Symbol), placement, value.OptionalIdentity(Key.FolderId), value.OptionalIdentity(Key.SplitGroupId),
            value.Date(Key.LastActivatedAt));
    }

    /// The tab a Space keeps, with its new identity and the folder and split
    /// it joins, which `folders` and `splits` map from the file's. Throws
    /// `ArchiveInvalid` for anything a Space would not keep.
    public TabState Materialize(Guid id, IReadOnlyDictionary<Guid, Guid> folders, IReadOnlyDictionary<Guid, Guid> splits) {
        Require(ImportText.IsKept(Title, BrowserTab.MaximumTitleLength) && ImportText.IsKept(Symbol, ImportText.MaximumSymbol));
        if (NativeContent is { } native)
            Require(ImportText.IsKept(native.Kind, MaximumNativeKind) && Url is null && SavedUrl is null);
        Require(ImportAddress.TryReadStored(Url, removesFragment: false, out var url));
        Require(ImportAddress.TryReadStored(SavedUrl, removesFragment: false, out var saved));
        Guid? folder = null;
        if (Placement.HoldsFolders && FolderId is { } source) folder = folders.TryGetValue(source, out var mapped) ? mapped
            : throw BrowserDataValue.Invalid();
        else Require(FolderId is null);
        bool isStartPage = NativeContent is null && url is null;
        string? address = url?.Spelling;
        return new(id, isStartPage ? StartPageTitle : Title, address, NativeContent,
            NativeContent is null && Placement.IsDurable ? saved?.Spelling ?? address : null,
            isStartPage ? StartPageSymbol : Symbol, FaviconUrl: null, IconAccent: null, StoredIconMode: null, Placement, folder,
            SplitGroupId is { } split && splits.TryGetValue(split, out var group) ? group : null, LastActivatedAt,
            PositionModifiedAt: null, isStartPage ? null : CustomTitle, isStartPage ? null : TitleModifiedAt, KeepsPageLoaded: false);
    }

    /// A Start Page, which a Space that brings no tab shows.
    public static TabState StartPage(Guid id, DateTimeOffset now) => new(id, StartPageTitle, Url: null, NativeContent: null,
        SavedUrl: null, StartPageSymbol, FaviconUrl: null, IconAccent: null, StoredIconMode: null, TabPlacement.Current,
        FolderId: null, SplitGroupId: null, now, PositionModifiedAt: null, CustomTitle: null, TitleModifiedAt: null,
        KeepsPageLoaded: false);

    private static void Require(bool condition) {
        if (!condition) throw BrowserDataValue.Invalid();
    }

    #endregion

    #region Actions - Writing

    /// The tab as a file keeps it: its page's title, and its addresses without
    /// credentials. A saved or pinned tab keeps the address it was saved at.
    public static BrowserDataTab From(TabState tab) {
        ArgumentNullException.ThrowIfNull(tab);
        string? saved = tab.SavedUrl ?? (tab.Placement.IsDurable ? tab.Url : null);
        return new(tab.Id, tab.Title, tab.NativeContent, ImportAddress.Written(tab.Url, removesFragment: false),
            ImportAddress.Written(saved, removesFragment: false), tab.Symbol, tab.Placement, tab.FolderId, tab.SplitGroupId,
            tab.LastActivatedAt);
    }

    public JsonObject Write() {
        var value = new JsonObject { [Key.Id] = BrowserDataFile.Identity(Id), [Key.Title] = Title };
        if (NativeContent is { } native) {
            var content = new JsonObject { [Key.Kind] = native.Kind };
            if (native.ResourceId is { } resource) content[Key.ResourceId] = BrowserDataFile.Identity(resource);
            value[Key.NativeContent] = content;
        }
        if (Url is not null) value[Key.Url] = Url;
        if (SavedUrl is not null) value[Key.SavedUrl] = SavedUrl;
        value[Key.Symbol] = Symbol;
        value[Key.Placement] = Placement.Name;
        if (FolderId is { } folder) value[Key.FolderId] = BrowserDataFile.Identity(folder);
        if (SplitGroupId is { } split) value[Key.SplitGroupId] = BrowserDataFile.Identity(split);
        value[Key.LastActivatedAt] = ImportDate.UnixMilliseconds(LastActivatedAt);
        return value;
    }

    #endregion
}
