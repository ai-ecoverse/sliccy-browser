using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Sessions the command palette searches, and the rows it answers for them.
internal static class PaletteFixtures {
    #region Actions - Sessions

    /// A saved session with only `tabs` and `history` in its one Space, each
    /// history entry first and last visited that many days ago.
    internal static (JsonNode Session, Guid Space) PaletteSession(JsonNode[] tabs,
        params (string Url, string Title, int Visits, double FirstDaysAgo, double LastDaysAgo)[] history) {
        var (document, space, _) = SavedSession();
        var saved = document["session"]!["spaces"]![0]!;
        saved["tabs"] = new JsonArray(tabs);
        saved["folders"] = new JsonArray();
        saved.AsObject().Remove("selectedTabID");
        double now = (DateTimeOffset.UtcNow - StoredSessionCodec.ReferenceEpoch).TotalSeconds;
        saved["history"] = new JsonArray([.. history.OrderBy(entry => entry.LastDaysAgo).Select(entry => (JsonNode)new JsonObject {
            ["id"] = Guid.NewGuid().ToString().ToUpperInvariant(),
            ["url"] = entry.Url,
            ["title"] = entry.Title,
            ["firstVisitedAt"] = now - entry.FirstDaysAgo * 86_400,
            ["lastVisitedAt"] = now - entry.LastDaysAgo * 86_400,
            ["visitCount"] = entry.Visits
        })]);
        return (document["session"]!, space);
    }

    internal static (JsonNode Session, Guid Space, Guid Shown) RankingSpace() {
        Guid shown = Guid.NewGuid();
        JsonObject Tab(Guid id, string title, string url, string placement, double hoursAgo) {
            var tab = OpenTab(id, title, url);
            tab["placement"] = placement;
            tab["lastActivatedAt"] = (DateTimeOffset.UtcNow.AddHours(-hoursAgo) - StoredSessionCodec.ReferenceEpoch).TotalSeconds;
            if (placement != "current") tab["savedURL"] = url;
            return tab;
        }
        static JsonObject Renamed(JsonObject tab, string name) {
            tab["customTitle"] = name;
            return tab;
        }
        var (session, space) = PaletteSession([
                Tab(shown, "Home", "https://home.example/", "current", 0),
                Tab(Guid.NewGuid(), "#general - Parlor", "https://parlor.example/channels/1/2", "current", 3),
                Tab(Guid.NewGuid(), "Pull requests · crest · Forge", "https://forge.example/crest/pulls", "current", 0.3),
                Tab(Guid.NewGuid(), "Inbox (3) – Post", "https://mail.post.example/inbox", "current", 1),
                Renamed(Tab(Guid.NewGuid(), "Mixer - Board | Tunes", "https://tunes.example/board", "current", 2), "Studio"),
                Tab(Guid.NewGuid(), "Calendar", "https://calendar.post.example/", "pinned", 30),
                Tab(Guid.NewGuid(), "Meeting notes | Pages", "https://pages.example/doc/1", "saved", 72),
                Tab(Guid.NewGuid(), "Settings | Forge", "https://forge.example/settings", "saved", 0.05)
            ],
            ("https://parlor.example/channels/1/2", "#general - Parlor", 40, 60, 0.1),
            ("https://wiki.example/Parlor", "Parlor - Wiki", 1, 3, 3),
            ("https://news.example/", "Tech Digest", 50, 100, 0.2),
            ("https://crest.example/notes", "Crest Browser Notes", 12, 40, 1),
            ("https://weather.example/", "Weather Forecast", 3, 9, 2),
            ("https://forge.example/settings", "Settings | Forge", 30, 60, 0.05));
        return (session, space, shown);
    }

    /// An open tab showing `url`, last used a week ago.
    internal static JsonObject OpenTab(Guid id, string title, string url) => new() {
        ["id"] = SwiftId(id),
        ["title"] = title,
        ["url"] = url,
        ["placement"] = "current",
        ["symbol"] = "globe",
        ["lastActivatedAt"] = (DateTimeOffset.UtcNow.AddDays(-7) - StoredSessionCodec.ReferenceEpoch).TotalSeconds
    };

    #endregion

    #region Actions - Asking

    /// What window `window` asks its palette for `text`, completing inline.
    internal static PaletteMatches Asking(TestDevice device, Guid window, string text) {
        var space = device.Space(window);
        return new(new(window, space, device.Tab(window, space), null, PaletteSurface.Location), text,
            new PaletteUnfiltered(), AllowsCompletion: true, Pasteboard: null, Remote: null);
    }

    /// Asks the typed palette to rank an ordinary edit.
    internal static PaletteMatches Matching(PaletteOrigin origin, string text) =>
        new(origin, text, new PaletteUnfiltered(), AllowsCompletion: true, Pasteboard: null, Remote: null);

    /// The rows in their keyboard order.
    internal static IReadOnlyList<PaletteRankedRow> Ranked(PaletteFrame frame) =>
        [.. frame.Groups.SelectMany(group => group.Rows)];

    #endregion
}
