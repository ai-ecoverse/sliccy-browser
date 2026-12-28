using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PaletteFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// What a window's palette reveals and sends away: it asks a search engine for
/// suggestions only where the person turned them on and never in a private
/// window, and over a locked Space it offers none of the Space's tabs or
/// history.
public sealed class PaletteTests {
    [Theory]
    [InlineData("persistent", true, true)]
    [InlineData("persistent", false, false)]
    [InlineData("private", true, false)]
    public void APaletteAsksForSearchSuggestionsOnlyWhereThePersonAllowsThemAndNeverInAPrivateWindow(string kind, bool enabled,
        bool asks) {
        var (document, space, _) = SavedSession();
        var session = document["session"]!;
        session["spaces"]![0]!["browsingPreferences"]!["searchSuggestionsEnabled"] = enabled;
        using var device = new TestDevice(session, WorkspaceKind.Named(kind));
        var window = device.Open(space);

        var answer = device.Query(Asking(device, window, "crest browser"));

        Assert.Equal(asks, answer.SuggestionAddress is not null);
        Assert.Null(device.Query(Asking(device, window, "   ")).SuggestionAddress);
        var reply = new PaletteRemoteReply(answer.SuggestionAddress ?? "https://suggest.example/", ["crest browser download", "Crest Browser"]);
        var merged = device.Query(Asking(device, window, "crest browser") with { Remote = reply });
        var suggestions = merged.Groups.Where(group => group.Section == PaletteSection.SearchSuggestions)
            .SelectMany(group => group.Rows).Select(row => row.Row.Title);
        Assert.Equal(asks ? ["crest browser download"] : Array.Empty<string>(), suggestions);
    }

    [Fact]
    public void APaletteOverALockedSpaceOffersNoneOfItsTabsOrHistory() {
        var session = GuardedSession();
        var identity = Identity(session);
        using var device = new TestDevice(session);
        var window = device.Open(identity.Space);
        PaletteFrame Asked(string text) => device.Query(Asking(device, window, text));

        foreach (var text in new[] { "", "reading", "earlier", "example.co" }) {
            var locked = Asked(text);
            Assert.All(locked.Groups, group => Assert.Contains(group.Section, new[] { PaletteSection.Intent, PaletteSection.Actions }));
            Assert.Null(locked.Continuation);
            Assert.Null(locked.SuggestionAddress);
        }
        Assert.Null(Asked("$yt cats").Entry);
        Assert.Empty(Asked("yt").ProviderChips);
        Assert.IsType<PaletteScopeMove>(Asked("@spaces work").Entry);

        Unlock(device.Send, device.Workspace, identity.Space);
        Assert.Contains(Asked("reading").Groups, group => group.Section == PaletteSection.Saved);
        Assert.NotNull(Asked("example.co").Continuation);
    }
}
