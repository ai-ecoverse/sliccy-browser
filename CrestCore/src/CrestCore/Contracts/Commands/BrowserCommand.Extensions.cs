using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    // Lists every extension of the shown Space.
    public static readonly BrowserCommand ListExtensions = new(Kinds.ListExtensions, name: "listExtensions",
        CommandSection.Extensions, title: "Extensions", symbol: "puzzlepiece.extension",
        requiredCapability: EngineCapability.Extensions, offersInPalette: false, offersInShortcuts: false,
        supportedOn: platform => platform.DrawsWindowLayout, needs: [CommandNeed.Space, CommandNeed.Unlocked, CommandNeed.ShownPage],
        actsOnPage: true,
        summary: "Lists this Space’s extensions, to run, pin and manage them.",
        button: new(CommandButtonView.Extensions), formerNames: ["extensions"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPageId is { } pageId) turn.Request(new PresentExtensions(pageId));
        });

    // Each press opens the next extension's popup, the pinned ones from left to
    // right and then the others, and the press after the last closes it.
    public static readonly BrowserCommand OpenNextExtension = new(Kinds.OpenNextExtension, name: "openNextExtension",
        CommandSection.Extensions, title: "Open Next Extension", symbol: "puzzlepiece.extension",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("e", Command)),
            new(DevicePlatform.Windows, Character("e", Command))
        ],
        searchTerms: "extensions popup menu cycle pinned toolbar", requiredCapability: EngineCapability.Extensions,
        needs: [CommandNeed.Space, CommandNeed.Unlocked, CommandNeed.NextExtension],
        actsOnPage: true, withoutWindow: CommandReach.QuickWindow,
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new OpenNextExtension()));

    #endregion
}
