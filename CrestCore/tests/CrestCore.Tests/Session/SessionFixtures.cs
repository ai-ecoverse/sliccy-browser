using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

namespace CrestCore.Tests;

/// Shared saved-session fixture for the native session, records, sync and
/// maintenance suites, in the shape the Swift encoder writes. It still carries
/// the selection fields older documents stored.
internal static class SessionFixtures {
    internal static JsonObject SwiftId(Guid value) => new() { ["rawValue"] = value.ToString().ToUpperInvariant() };

    internal static Guid SpaceId(JsonNode space) => Guid.Parse(space["id"]!["rawValue"]!.GetValue<string>());

    /// The changes an intent answered without the saves the storage worker
    /// finished meanwhile, which join the pending batch whenever the worker
    /// gets to them.
    internal static IReadOnlyList<Change> Own(IReadOnlyList<Change> changes) => [.. changes.Where(change => change is not Saved)];

    /// A Space's branding and browsing preferences as the Swift encoder wrote them.
    internal const string SavedBranding = """
        {"renderingVersion":5,"bannerPattern":"diagonal","colors":[{"green":0.055,"red":0.235,"blue":0.102,"alpha":1},
        {"green":0.125,"red":0.447,"blue":0.188,"alpha":1}],"gradientAngle":0,"themeMode":"banner","bannerStrength":1,
        "iconStyle":"layeredCrest","readabilityFade":0.45,"textColorMode":"automatic","hasCustomAppearance":false,
        "crest":{"ordinaryColorIndex":1,"divisionCount":4,"symbolColorIndex":1,"chargeWeight":"bold","depth":"none","edgeWidth":0,
        "showsOutline":false,"plateScale":1,"sealTeeth":12,"sheenAngle":45,"symbol":"lion","backplateColorIndex":0,"trimColorIndex":1,
        "edgeColorIndex":1,"trimWeight":0.75,"ordinaryWidth":1,"fieldDivision":"plain","secondaryFieldColorIndex":1,"chargeScale":1.2,
        "trim":"line","finish":"flat","ordinary":"none","backplate":"shield","chargeLayout":"single","chargeOffset":0,"trimDetail":12},
        "folderColorIntensity":0,"keepsControlsReadable":true,"showsTexture":false}
        """;
    internal const string SavedBrowsingPreferences = """
        {"contentBlockingPolicy":"balanced","searchSuggestionsEnabled":false,"searchProvider":"duckDuckGo","customSearchProviders":[],
        "selectedSearchProviderID":"duckDuckGo","dataRetention":{"archive":"forever","history":"forever","downloads":"forever"},
        "currentTabCleanupPolicy":"after12Hours"}
        """;
    internal static (JsonObject Document, Guid Space, Guid Tab) SavedSession() {
        var space = Guid.NewGuid(); var tab = Guid.NewGuid();
        var folder = Guid.NewGuid();
        JsonObject savedTab = new() {
            ["id"] = SwiftId(tab),
            ["title"] = "Observed page",
            ["url"] = "https://example.com/article#one",
            ["placement"] = "saved",
            ["folderID"] = SwiftId(folder),
            ["savedURL"] = "https://example.com/",
            ["symbol"] = "crest.emoji:🌊",
            ["customTitle"] = "My reading",
            ["lastActivatedAt"] = 800000000.25,
            ["positionModifiedAt"] = 799999999.125,
            ["titleModifiedAt"] = 799999998.75,
            ["splitGroupID"] = SwiftId(Guid.NewGuid()),
            ["keepsPageLoaded"] = true,
            ["faviconURL"] = "https://example.com/favicon.ico",
            ["iconAccent"] = new JsonObject { ["red"] = 0.25, ["green"] = 0.5, ["blue"] = 0.75 }
        };
        JsonObject savedSpace = new() {
            ["id"] = SwiftId(space),
            ["profile"] = new JsonObject { ["id"] = Guid.NewGuid().ToString().ToUpperInvariant() },
            ["name"] = "Reading",
            ["symbol"] = "book",
            ["accent"] = "teal",
            ["accessPolicy"] = "open",
            ["branding"] = JsonNode.Parse(SavedBranding),
            ["browsingPreferences"] = JsonNode.Parse(SavedBrowsingPreferences),
            ["credentialPreferences"] = new JsonObject {
                ["isEnabled"] = false,
                ["syncsCrestPasswordsWithICloud"] = true,
                ["alsoOffersSaveToSystemPasswords"] = false
            },
            ["isSavedTabsExpanded"] = true,
            ["splitGroups"] = new JsonArray(),
            ["tabs"] = new JsonArray(savedTab),
            ["selectedTabID"] = SwiftId(tab),
            ["folders"] = new JsonArray(new JsonObject {
                ["id"] = SwiftId(folder),
                ["title"] = "Articles",
                ["location"] = "saved",
                ["isCollapsed"] = true,
                ["symbol"] = "book",
                ["color"] = new JsonObject { ["red"] = 0.7 }
            }),
            ["archivedTabs"] = new JsonArray(),
            ["history"] = new JsonArray(new JsonObject {
                ["id"] = Guid.NewGuid().ToString().ToUpperInvariant(),
                ["url"] = "https://example.com/article",
                ["title"] = "Earlier visit",
                ["firstVisitedAt"] = 799999990.0,
                ["lastVisitedAt"] = 800000000.0,
                ["visitCount"] = 4
            })
        };
        return (new JsonObject {
            ["session"] = new JsonObject {
                ["spaces"] = new JsonArray(savedSpace),
                ["selectedSpaceID"] = SwiftId(space),
                ["defaultSpaceID"] = SwiftId(space),
                ["disposableSeedMarker"] = Guid.NewGuid().ToString()
            }
        }, space, tab);
    }

    internal static byte[] Bytes(JsonNode value) => Encoding.UTF8.GetBytes(value.ToJsonString());

    internal static Guid ProfileId(JsonNode space) => Guid.Parse(space["profile"]!["id"]!.GetValue<string>());

    internal static Guid TabId(JsonNode space, int index) => SpaceId(space["tabs"]![index]!);

    /// A saved session with a second Space of its own profile.
    internal static JsonNode TwoSpaceSession() {
        var session = SavedSession().Document["session"]!;
        session["spaces"]!.AsArray().Add(SavedSession().Document["session"]!["spaces"]![0]!.DeepClone());
        return session;
    }

    internal static JsonNode GuardedSession(bool withOpenSecondSpace = false) {
        var session = SavedSession().Document["session"]!;
        session["spaces"]![0]!["accessPolicy"] = "deviceOwnerAuthentication";
        if (withOpenSecondSpace)
            session["spaces"]!.AsArray().Add(SavedSession().Document["session"]!["spaces"]![0]!.DeepClone());
        return session;
    }

    internal static SpaceAccessAssignment Identity(JsonNode session) => new(
        Guid.Parse(session["spaces"]![0]!["id"]!["rawValue"]!.GetValue<string>()),
        Guid.Parse(session["spaces"]![0]!["profile"]!["id"]!.GetValue<string>()));

    internal static void Unlock(Func<Intent, IReadOnlyList<Change>> send, Guid workspace, Guid space) =>
        TestGrants.Unlock(send, workspace, space);

    /// The selection of `tabs`, as the window saw it.
    internal static TabSelection Picking(params Guid[] tabs) => new(tabs, [], tabs);

    internal static IReadOnlyList<PlatformAction> PlatformActionsIn(IReadOnlyList<Change> changes) =>
        [.. changes.OfType<PlatformActionRequested>().Select(requested => requested.Action)];

    /// The maximal stored-session fixture.
    internal static JsonNode MaximalDocument() => JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Session",
        "Fixtures", "maximal-session.json")))!;

    /// A new ordinary Space of its own.
    internal static SpaceState NewSpace() =>
        SpaceTemplate.For(privateBrowsing: false).Make(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid, number: 1, DateTimeOffset.UnixEpoch);

    /// Names the first tab of `session`'s first Space `title`, in `workspace`.
    internal static RenameTab Renaming(Guid workspace, JsonNode session, string title) {
        var space = session["spaces"]![0]!;
        return new(workspace, SpaceId(space), SpaceId(space["tabs"]![0]!), title);
    }

    internal static Guid[] Tabs(NativeSessionAuthority core, int space = 0) => [.. core.Current.Spaces[space].Tabs.Select(tab => tab.Id)];

    internal static CommandContext ContextFor(Guid? windowId, Guid? pageId = null,
        InterfaceLayoutDirection? layout = null, CommandPageFacts? pageFacts = null, params CommandFront[] inFront) =>
        new(windowId, pageId, layout ?? InterfaceLayoutDirection.LeftToRight, pageFacts, InFront: inFront);
}

/// Compares what two windows show, the Space and the tab in each Space,
/// leaving out what the core derives from them.
internal sealed class ShownComparer : IEqualityComparer<(Guid Space, IReadOnlyList<ShownTab> Tabs)> {
    public bool Equals((Guid Space, IReadOnlyList<ShownTab> Tabs) left, (Guid Space, IReadOnlyList<ShownTab> Tabs) right) =>
        left.Space == right.Space && left.Tabs.SequenceEqual(right.Tabs);

    public int GetHashCode((Guid Space, IReadOnlyList<ShownTab> Tabs) value) => value.Space.GetHashCode();
}
