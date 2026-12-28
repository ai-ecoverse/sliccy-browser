using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

using Key = CrestCore.Application.BrowserDataFile.Key;

namespace CrestCore.Application;

/// A Space as a Crest browser-data file keeps it: its name and look, folders,
/// tabs, splits, archive, history and browsing preferences, with the
/// identities the file spells. The Space's identity, profile, credential
/// preferences and lock never leave the device, and an import gives every
/// record a new identity.
internal sealed record BrowserDataSpace(string Name, string Symbol, SpaceAccent Accent, SpaceBranding? Branding,
    IReadOnlyList<BrowserDataFolder> Folders, IReadOnlyList<BrowserDataTab> Tabs, IReadOnlyList<BrowserDataSplit>? Splits,
    IReadOnlyList<BrowserDataArchivedTab> ArchivedTabs, IReadOnlyList<BrowserDataHistoryEntry> History,
    BrowsingPreferences BrowsingPreferences, Guid? SelectedTabId) {
    #region Actions - Reading

    public static BrowserDataSpace Read(BrowserDataValue value) {
        var accent = SpaceAccent.Named(value.Text(Key.Accent)) ?? throw BrowserDataValue.Invalid();
        var branding = value.OptionalNested(Key.Branding) is { } look ? StoredSessionCodec.DecodeBranding(look.Object) : null;
        var browsing = StoredSessionCodec.DecodeBrowsingPreferences(value.Nested(Key.BrowsingPreferences).Object);
        return new(value.Text(Key.Name), value.Text(Key.Symbol), accent, branding,
            [.. value.Items(Key.Folders).Select(BrowserDataFolder.Read)], [.. value.Items(Key.Tabs).Select(BrowserDataTab.Read)],
            value.OptionalItems(Key.SplitGroups)?.Select(BrowserDataSplit.Read).ToArray(),
            [.. value.Items(Key.ArchivedTabs).Select(BrowserDataArchivedTab.Read)],
            [.. value.Items(Key.History).Select(BrowserDataHistoryEntry.Read)], browsing, value.OptionalIdentity(Key.SelectedTabId));
    }

    /// The Space an import brings: every record with a new identity from
    /// `ids`, folders in the order the sidebar lists them, a Start Page opened
    /// `now` when it holds no tab, and each history address once. Throws
    /// `ArchiveInvalid` for anything a Space would not keep.
    public SpaceState Materialize(IIdSource ids, DateTimeOffset now) {
        ArgumentNullException.ThrowIfNull(ids);
        Require(ImportText.IsKept(Name, SpaceCustomization.MaximumNameLength) && ImportText.IsKept(Symbol, ImportText.MaximumSymbol));
        Require(Folders.Count <= FolderTree.MaximumCount && Tabs.Count <= BrowserTabCollection.MaximumTabs
            && ArchivedTabs.Count <= BrowserTabCollection.MaximumTabs && History.Count <= HistoryEntryState.MaximumEntries);

        Dictionary<Guid, Guid> folderIds = [];
        foreach (var folder in Folders) Require(folderIds.TryAdd(folder.Id, ids.Next()));
        var folders = Folders.Select(folder => folder.Materialize(folderIds[folder.Id], folder.ParentId is { } parent
            ? parent != folder.Id && folderIds.TryGetValue(parent, out var mapped) ? mapped : throw BrowserDataValue.Invalid()
            : null)).ToArray();
        IReadOnlyList<FolderState> ordered;
        try {
            ordered = FolderTree.SettledGroups(new FolderTree(folders).DisplayOrder());
        } catch (BrowserRuleException) {
            throw BrowserDataValue.Invalid();
        }

        Dictionary<Guid, Guid> splitIds = [];
        foreach (var split in Tabs.Select(tab => tab.SplitGroupId).OfType<Guid>()) splitIds.TryAdd(split, ids.Next());
        Dictionary<Guid, Guid> tabIds = [];
        List<TabState> tabs = [];
        var counts = new Dictionary<TabPlacement, int>();
        foreach (var tab in Tabs) {
            Require(!tabIds.ContainsKey(tab.Id));
            counts[tab.Placement] = counts.GetValueOrDefault(tab.Placement) + 1;
            Require(tab.Placement.Holds(counts[tab.Placement]));
            var kept = tab.Materialize(ids.Next(), folderIds, splitIds);
            tabIds[tab.Id] = kept.Id;
            tabs.Add(kept);
        }
        if (tabs.Count == 0) tabs.Add(BrowserDataTab.StartPage(ids.Next(), now));
        var locations = folders.ToDictionary(folder => folder.Id, folder => folder.Location);
        Require(tabs.All(tab => tab.FolderId is not { } held
            || locations.TryGetValue(held, out var location) && location == tab.Placement));
        // A group goes with its last tab, so one the file left empty is not kept.
        var heldFolders = tabs.Select(tab => tab.FolderId).OfType<Guid>().ToHashSet();
        ordered = [.. ordered.Where(folder => !folder.IsGroup || heldFolders.Contains(folder.Id))];

        HashSet<Guid> seenSplits = [];
        var splits = (Splits ?? []).Select(split => {
            Require(seenSplits.Add(split.Id) && splitIds.ContainsKey(split.Id));
            return split.Materialize(splitIds[split.Id]);
        }).ToArray();
        HashSet<Guid> seenArchived = [];
        var archived = ArchivedTabs.Select(entry => {
            Require(seenArchived.Add(entry.Tab.Id) && !tabIds.ContainsKey(entry.Tab.Id));
            return entry.Materialize(ids.Next());
        }).ToArray();
        var history = BrowserDataHistoryEntry.Materialize(History, HistoryEntryState.MaximumEntries, ids.Next);
        if (SelectedTabId is { } selected) Require(tabIds.ContainsKey(selected));

        var settings = new SpaceSettings(Name, Symbol, Accent, SpaceBranding.Kept(Branding, Accent, Symbol), BrowsingPreferences,
            StoredSessionCodec.DefaultCredentialPreferences, SpaceAccessPolicy.Open, IsSavedTabsExpanded: true,
            SavedTabsExpansionModifiedAt: null);
        return new(ids.Next(), ids.Next(), settings,
            [.. ordered.Select(folder => folder with {
                OrderAnchorTabId = folder.OrderAnchorTabId is { } anchor && tabIds.TryGetValue(anchor, out var tab) ? tab : null
            })],
            tabs, splits, archived, history);
    }

    private static void Require(bool condition) {
        if (!condition) throw BrowserDataValue.Invalid();
    }

    #endregion

    #region Actions - Writing

    /// The Space as a file keeps it. Selection is window state, so a file
    /// never names one.
    public static BrowserDataSpace From(SpaceState space) {
        ArgumentNullException.ThrowIfNull(space);
        var settings = space.Settings;
        return new(settings.Name, settings.Symbol, settings.Accent, SpaceBranding.Announced(settings.Look),
            [.. space.Folders.Select(BrowserDataFolder.From)], [.. space.Tabs.Select(BrowserDataTab.From)],
            [.. space.SplitGroups.Select(BrowserDataSplit.From)], [.. space.ArchivedTabs.Select(BrowserDataArchivedTab.From)],
            [.. space.History.Select(BrowserDataHistoryEntry.From)], settings.BrowsingPreferences, SelectedTabId: null);
    }

    public JsonObject Write() {
        var value = new JsonObject {
            [Key.Name] = Name,
            [Key.Symbol] = Symbol,
            [Key.Accent] = Accent.Name
        };
        if (Branding is { } branding) value[Key.Branding] = StoredSessionCodec.Encode(branding);
        value[Key.Folders] = new JsonArray([.. Folders.Select(folder => (JsonNode)folder.Write())]);
        value[Key.Tabs] = new JsonArray([.. Tabs.Select(tab => (JsonNode)tab.Write())]);
        if (Splits is not null) value[Key.SplitGroups] = new JsonArray([.. Splits.Select(split => (JsonNode)split.Write())]);
        value[Key.ArchivedTabs] = new JsonArray([.. ArchivedTabs.Select(archived => (JsonNode)archived.Write())]);
        value[Key.History] = new JsonArray([.. History.Select(entry => (JsonNode)entry.Write())]);
        value[Key.BrowsingPreferences] = StoredSessionCodec.Encode(BrowsingPreferences);
        if (SelectedTabId is { } selected) value[Key.SelectedTabId] = BrowserDataFile.Identity(selected);
        return value;
    }

    #endregion
}
