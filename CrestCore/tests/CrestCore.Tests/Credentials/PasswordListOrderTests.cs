using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// The one order and search every list of saved passwords shows.
public sealed class PasswordListOrderTests {
    #region Static Variables

    private static readonly CrestApp Area = new();

    #endregion

    #region Actions - Fixtures

    private static ListedPassword Listed(string host, string username, string? name = null, string? notes = null, double updated = 1,
        double? used = null, double? changed = null, PasswordConcern? concern = null, string? authentication = null) =>
        new(Guid.NewGuid(), new CredentialOrigin("https", host, 443), [], username, name, notes, authentication,
            concern is null ? [] : [concern], updated, used, changed);

    private static IReadOnlyList<string> Shown(IReadOnlyList<ListedPassword> entries, string search = "", PasswordSort? sort = null,
        PasswordConcern? concern = null) =>
        [.. Area.Query(new PasswordListOrder(entries, search, sort ?? PasswordSort.ByName, concern)).Ids
            .Select(id => entries.Single(entry => entry.Id == id)).Select(entry => $"{entry.Username}@{entry.Origin.Host}")];

    #endregion

    #region Actions - Ordering

    [Fact]
    public void PasswordsSortBySiteThenAccountAsAPersonReadsThem() {
        Assert.Equal(["@a2.test", "user2@a2.test", "user02@a2.test", "user10@a2.test", "zoe@a2.test", "zoë@a2.test", "ann@a10.test"],
            Shown([Listed("a10.test", "ann"), Listed("a2.test", "zoë"), Listed("a2.test", "user10"), Listed("a2.test", "user02"),
                Listed("a2.test", "zoe"), Listed("a2.test", ""), Listed("a2.test", "user2")]));

        ListedPassword[] twins = [Listed("same.test", "same"), Listed("same.test", "same"), Listed("same.test", "same")];
        Assert.Equal(twins.Select(twin => twin.Id).Order(),
            Area.Query(new PasswordListOrder(twins, "", PasswordSort.ByLastUse, null)).Ids);
    }

    [Fact]
    public void NameFollowsTheNameEachLoginShowsAndWebsiteItsSite() {
        ListedPassword[] entries = [Listed("b.test", "two"), Listed("zebra.test", "zed", name: "Aardvark club")];
        Assert.Equal(["zed@zebra.test", "two@b.test"], Shown(entries, sort: PasswordSort.ByName));
        Assert.Equal(["two@b.test", "zed@zebra.test"], Shown(entries, sort: PasswordSort.BySite));
    }

    [Fact]
    public void DatedSortsPutTheLatestFirstAndTheUndatedLast() {
        ListedPassword[] entries = [Listed("a.test", "never"), Listed("b.test", "early", updated: 9, used: 2, changed: 3),
            Listed("c.test", "late", updated: 5, used: 4), Listed("d.test", "also never")];
        Assert.Equal(["late@c.test", "early@b.test", "never@a.test", "also never@d.test"], Shown(entries, sort: PasswordSort.ByLastUse));
        Assert.Equal(["late@c.test", "early@b.test", "never@a.test", "also never@d.test"], Shown(entries, sort: PasswordSort.ByLastChange));
    }

    #endregion

    #region Actions - Searching

    [Fact]
    public void ASearchLooksInEverythingTheLoginSaysAndKeepsItsConcern() {
        ListedPassword[] entries = [Listed("a.test", "one", notes: "Hausnummer 4, Große Straße"), Listed("b.test", "JOSÉ"),
            Listed("c.test", "three", name: "Bank", concern: PasswordConcern.Weak),
            Listed("d.test", "four", authentication: "Realm Office") with { Sites = [new("https", "added.test", 8443)] },
            Listed("e.test", "five", notes: "\uFFFEti\u00EA\u0301ng")];
        Assert.Equal(["one@a.test"], Shown(entries, " grosse strasse "));
        Assert.Equal(["JOSÉ@b.test"], Shown(entries, "josé"));
        Assert.Empty(Shown(entries, "jose"));
        Assert.Equal(["five@e.test"], Shown(entries, "ti\u1EBFng"));
        Assert.Equal(["three@c.test"], Shown(entries, "bank"));
        Assert.Equal(["four@d.test"], Shown(entries, "added.test:8443"));
        Assert.Equal(["four@d.test"], Shown(entries, "office"));
        Assert.Equal(["three@c.test"], Shown(entries, ".test", concern: PasswordConcern.Weak));
        Assert.Empty(Shown(entries, "one", concern: PasswordConcern.Weak));
    }

    #endregion
}
