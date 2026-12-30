using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// Which commands an agent may run. Offering one more to agents, or no longer
/// asking the person about one, is a decision about what an agent may do in a
/// signed-in browser, so it changes this list too.
public sealed class AgentCommandAccessTests {
    [Fact]
    public void OnlyTheseCommandsRunForAnAgentWithoutAskingThePerson() => Assert.Equal([
        "archiveTab", "back", "duplicateTab", "forward", "reloadFromOrigin", "reloadPage", "stopLoading",
        "toggleSelectedTabPinned", "toggleSelectedTabSaved"
    ], Named(command => command.Agents is { IsOffered: true, AsksPerson: false }));

    [Fact]
    public void ThePersonAgreesEachTimeBeforeTheseRunForAnAgent() => Assert.Equal([
        "clearAllTabs", "clearSiteCache", "clearSiteCookies", "clearUnpinnedTabs", "newBlankWindow", "newPrivateWindow",
        "newQuickWindow", "newWindow"
    ], Named(command => command.Agents.AsksPerson));

    private static IEnumerable<string> Named(Func<BrowserCommand, bool> matches) =>
        BrowserCommand.All.Where(matches).Select(command => command.Name).Order(StringComparer.Ordinal);
}
