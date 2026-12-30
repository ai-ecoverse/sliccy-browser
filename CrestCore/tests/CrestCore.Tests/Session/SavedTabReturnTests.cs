using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A saved tab that closing returns to its saved address keeps the name the
/// person gave it, and a record older than saved pages' titles and images
/// wears no image rather than the page it left.
public sealed class SavedTabReturnTests {
    /// A saved tab with no rename, whose icon follows its page, that closes
    /// as `policy` says, showing `url`, and a live page for it unless it is
    /// not `loaded`.
    private static (CrestApp App, Engine Engine, Guid Page, Guid Workspace, Guid Window, Guid Space, Guid Tab)
        SavedTabClosing(string policy, string url = "https://example.com/", bool loaded = true) {
        var (document, space, tab) = SavedSession();
        var session = document["session"]!;
        var saved = session["spaces"]![0]!["tabs"]![0]!.AsObject();
        saved["url"] = url;
        saved["symbol"] = TabIconMode.WebSymbol;
        saved.Remove("customTitle");
        saved.Remove("titleModifiedAt");
        saved.Remove("splitGroupID");
        session["appPreferences"] = new JsonObject { ["savedTabClosePolicy"] = policy };
        var (app, engine, _, workspace, window) = PageHost(session);
        var page = Guid.NewGuid();
        if (!loaded) return (app, engine, page, workspace, window, space, tab);
        app.Send(new OpenPage(page, workspace, space, tab, window));
        app.Report(engine, new PageCreated(page));
        app.Drain();
        return (app, engine, page, workspace, window, space, tab);
    }

    /// Shows the document at `url`, titled `title`, with its own icon and
    /// `accent` behind it, and answers what the image kept for the tab's saved
    /// page became.
    private static IReadOnlyList<TabSavedImageChanged> ShowDocument(CrestApp app, Engine engine, Guid page, string url,
        string title, TabIconAccent? accent = null) {
        var changes = Browse(app, engine, page, url, title);
        app.Report(engine, new PageIconChanged(page, url, accent));
        app.Drain();
        return [.. changes.OfType<TabSavedImageChanged>()];
    }

    [Fact]
    public void AnotherIconForTheSameAddressIsAnnouncedAgain() {
        // An engine first stands in a globe for the site's own icon, for one address.
        const string url = "https://example.com/";
        var (app, engine, page, _, _, _, tab) = SavedTabClosing("returnToSavedURL");
        using var disposal = app;
        Browse(app, engine, page, url, "Home");
        for (int icon = 0; icon < 2; icon++) {
            app.Report(engine, new PageIconChanged(page, url, Accent: null));
            var assigned = Assert.Single(app.Drain().OfType<TabFaviconAssigned>());
            Assert.Equal((tab, true, page), (assigned.TabId, assigned.Adopts, assigned.PageId));
        }
    }

    [Fact]
    public void ASavedTabsNameStaysAndAnOlderRecordShowsNoImageWhenClosingReturnsThem() {
        // A name the person gave the tab stays across the return.
        var (app, engine, page, workspace, window, space, tab) = SavedTabClosing("returnToSavedURL");
        using (app) {
            var authority = app.Workspace(workspace);
            app.Send(new RenameTab(workspace, space, tab, "Mine"));
            ShowDocument(app, engine, page, "https://example.com/", "Home");
            ShowDocument(app, engine, page, "https://example.com/away", "Away page");
            app.Send(new CloseTab(workspace, window, space, tab));
            var returned = authority.Current.Spaces[0].Tabs.Single(candidate => candidate.Id == tab);
            Assert.Equal(("https://example.com/", "Mine", "Home"), (returned.Url, returned.DisplayTitle, returned.Title));
        }

        // A tab written away from its saved page before saved pages kept a
        // title and image keeps its title, and wears no image rather than the
        // page it left.
        (app, _, _, workspace, window, space, tab) = SavedTabClosing("returnToSavedURL", "https://example.com/article#one");
        using (app) {
            var authority = app.Workspace(workspace);
            var closed = app.Send(new CloseTab(workspace, window, space, tab));
            var returned = authority.Current.Spaces[0].Tabs.Single(candidate => candidate.Id == tab);
            Assert.Equal(("https://example.com/", "Observed page", null), (returned.Url, returned.DisplayTitle, returned.FaviconUrl));
            Assert.Equal([new TabSavedImageChanged(workspace, tab, TabSavedImageChange.Restore, null)],
                closed.OfType<TabSavedImageChanged>());
        }
    }

    [Fact]
    public void ASavedTabNamesThePageItStaysOnInsteadOfReturning() {
        var (app, engine, page, workspace, _, space, tab) = SavedTabClosing("returnToSavedURL");
        using var disposal = app;
        const string home = "https://example.com/", away = "https://example.com/away";
        TabState Shown() => app.Workspace(workspace).Current.Spaces[0].Tabs.Single(candidate => candidate.Id == tab);
        ShowDocument(app, engine, page, home, "Home");
        ShowDocument(app, engine, page, away, "Away page");
        var before = Shown();

        // The load ends before it began, and later the person stays.
        foreach (var asks in (bool[])[false, true]) {
            app.Send(new ReturnToSavedAddress(workspace, space, tab));
            app.Send(new LoadAddress(page, home));
            Assert.Equal((home, "Home"), (Shown().Url, Shown().Title));
            var heading = Showing(away, isLoading: true) with { PendingUrl = home };
            app.Report(engine, new PageStateChanged(page, heading));
            if (asks) {
                var prompt = Guid.NewGuid();
                app.Report(engine, new ScriptDialogOpened(prompt, page,
                    new ScriptDialogQuestion(JavaScriptDialogKind.BeforeUnload, Message: "", DefaultText: "", SourceUrl: away)));
                app.Send(new AnswerScriptDialog(prompt, Accepted: false, Text: null));
            } else app.Report(engine, new PageStateChanged(page, heading with { IsLoading = false }));
            Assert.Equal((away, "Away page", true, "Home", before.FaviconUrl),
                (Shown().Url, Shown().Title, Shown().IsAwayFromSavedAddress, Shown().SavedTitle, Shown().FaviconUrl));
        }
    }

    [Fact]
    public void ATypedAddressBecomesASavedTabsOwnAndOnlyATabWithNoPageGoesWithIt() {
        // A loaded page stays, away from the address typed without its scheme.
        var (app, _, _, workspace, _, space, tab) = SavedTabClosing("returnToSavedURL");
        using (app) {
            var authority = app.Workspace(workspace);
            TabState Edited() => authority.Current.Spaces[0].Tabs.Single(candidate => candidate.Id == tab);

            app.Send(new EditSavedAddress(workspace, space, tab, "meet.google.com/new"));
            Assert.Equal(("https://example.com/", "https://meet.google.com/new", true),
                (Edited().Url, Edited().SavedAddress, Edited().IsAwayFromSavedAddress));
            app.Send(new ReturnToSavedAddress(workspace, space, tab));
            Assert.Equal("https://meet.google.com/new", Edited().Url);

            // A host alone is kept as an engine reports its page, so arriving there is not being away.
            app.Send(new EditSavedAddress(workspace, space, tab, "example.org"));
            Assert.Equal("https://example.org/", Edited().SavedAddress);

            // So are other spellings of the scheme and the slashes after it, with the path as it was typed.
            foreach (var (typed, saved) in new[] {
                ("HTTPS://Example.org", "https://example.org/"),
                ("Https://example.org/Reports?Year=2026#Top", "https://example.org/Reports?Year=2026#Top"),
                ("https:\\\\example.org/Reports?Year=2026#Top", "https://example.org/Reports?Year=2026#Top"),
                ("https:/\\example.org:8443", "https://example.org:8443/"),
                ("http:\\\\example.org:80/a", "http://example.org/a"),
                ("https:\\\\bücher.example", "https://xn--bcher-kva.example/"),
            }) {
                app.Send(new EditSavedAddress(workspace, space, tab, typed));
                Assert.Equal(saved, Edited().SavedAddress);
            }
            app.Send(new EditSavedAddress(workspace, space, tab, "example.org"));

            // A search, an address that carries a user name, and a host ended by a backslash, which is no
            // address at all, name no address a Space holds.
            foreach (var refused in new[] { "new meeting", "https://name:password@example.org/", "https://example.org\\reports", "" }) {
                Assert.IsType<UnsupportedAddress>(Assert.Throws<Rejected>(() =>
                    app.Send(new EditSavedAddress(workspace, space, tab, refused))).Rejection);
            }
            Assert.Equal("https://example.org/", Edited().SavedAddress);
        }

        // A tab at its saved address with no page goes with it, named by the host it goes to.
        (app, _, _, workspace, _, space, tab) = SavedTabClosing("returnToSavedURL", loaded: false);
        using (app) {
            var authority = app.Workspace(workspace);
            app.Send(new EditSavedAddress(workspace, space, tab, "https://docs.example/deck/edit#slide=1"));
            var edited = authority.Current.Spaces[0].Tabs.Single(candidate => candidate.Id == tab);
            Assert.Equal(("https://docs.example/deck/edit#slide=1", "https://docs.example/deck/edit#slide=1", "docs.example"),
                (edited.Url, edited.SavedAddress, edited.Title));
        }
    }
}
