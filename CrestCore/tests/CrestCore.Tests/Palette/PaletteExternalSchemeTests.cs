using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PaletteFixtures;

namespace CrestCore.Tests;

public sealed class PaletteExternalSchemeTests {
    #region Actions - External URL schemes

    /// A registered custom URL scheme leads the palette with an external
    /// handoff move, no alternate tab openings, no search suggestions, and a
    /// web search fallback row right below it.
    [Theory]
    [InlineData("obsidian://new?file=Note&clipboard", "Obsidian")]
    [InlineData("slack://", "Slack")]
    [InlineData("mailto:user@example.com", "Mail")]
    public void PaletteOffersRegisteredExternalSchemeWithSearchFallback(string input, string appName) {
        var (session, space) = PaletteSession([]);
        session["spaces"]![0]!["browsingPreferences"]!["searchSuggestionsEnabled"] = true;
        using var device = new TestDevice(session, platform: DevicePlatform.Desktop);
        var window = device.Open(space);
        var question = Asking(device, window, input) with { ExternalApplicationName = appName };
        var frame = device.Query(question);
        var rows = Ranked(frame);

        Assert.True(rows.Count >= 2);
        Assert.Equal(PaletteRowKind.OpenExternalApplication, rows[0].Row.Kind);
        Assert.Equal(input, rows[0].Row.Subtitle);
        var move = Assert.IsType<PaletteOpenExternalMove>(rows[0].Primary.Move);
        Assert.Equal(question.Origin, move.Origin);
        Assert.Equal(input, move.Address);
        Assert.Empty(rows[0].Alternates);
        Assert.Equal(PaletteRowKind.Search, rows[1].Row.Kind);
        Assert.Null(frame.SuggestionAddress);
        Assert.Null(frame.Continuation);
        Assert.Null(device.Query(question with { ExternalApplicationName = null }).SuggestionAddress);
    }

    /// On platforms that verify handlers, search operators and unregistered
    /// schemes stay web searches, and Paste and Go ignores external schemes.
    [Theory]
    [InlineData("site:example.com")]
    [InlineData("filetype:pdf")]
    [InlineData("obsidian://open")]
    public void PaletteFallsBackToSearchForUnregisteredSchemes(string input) {
        var (session, space) = PaletteSession([]);
        using var device = new TestDevice(session, platform: DevicePlatform.Desktop);
        var window = device.Open(space);
        var frame = device.Query(Asking(device, window, input));
        var rows = Ranked(frame);

        Assert.NotEmpty(rows);
        Assert.Equal(PaletteRowKind.Search, rows[0].Row.Kind);

        var resting = device.Query(Asking(device, window, "") with { Pasteboard = "obsidian://open" });
        Assert.DoesNotContain(Ranked(resting), row => row.Row.Kind == PaletteRowKind.PasteAndGo);
    }

    /// Schemeless addresses that embed another URL in their path or query still
    /// resolve as web addresses rather than falling back to search.
    [Theory]
    [InlineData("example.com/?next=https://other.com", "https://example.com/?next=https://other.com")]
    [InlineData("localhost:3000/?redirect=https://other.com", "http://localhost:3000/?redirect=https://other.com")]
    public void SchemelessAddressAllowsEmbeddedSchemeInPathOrQuery(string input, string expectedUrl) {
        var (session, space) = PaletteSession([]);
        using var device = new TestDevice(session, platform: DevicePlatform.Desktop);
        var window = device.Open(space);
        var frame = device.Query(Asking(device, window, input));
        var rows = Ranked(frame);

        Assert.NotEmpty(rows);
        Assert.Equal(PaletteRowKind.OpenAddress, rows[0].Row.Kind);
        Assert.Equal(expectedUrl, rows[0].Row.Address);
    }

    /// Blocked, browser-owned, and internal schemes never produce an external
    /// handoff row even when the host passes an application name.
    [Theory]
    [InlineData("javascript:alert(1)")]
    [InlineData("data:text/html,<h1>test</h1>")]
    [InlineData("blob:https://example.com/0f1e")]
    [InlineData("about:settings")]
    [InlineData("chrome://settings")]
    [InlineData("crest://settings")]
    [InlineData("chrome-extension://abcdefghijklmnopabcdefghijklmnop/popup.html")]
    [InlineData("file:///tmp/example.txt")]
    [InlineData("https://example.com")]
    public void PaletteNeverHandsOffBlockedOrBrowserOwnedSchemes(string input) {
        var (session, space) = PaletteSession([]);
        using var device = new TestDevice(session, platform: DevicePlatform.Desktop);
        var window = device.Open(space);
        var frame = device.Query(Asking(device, window, input) with { ExternalApplicationName = "Example App" });

        Assert.DoesNotContain(Ranked(frame), row => row.Row.Kind == PaletteRowKind.OpenExternalApplication);
    }

    #endregion
}
