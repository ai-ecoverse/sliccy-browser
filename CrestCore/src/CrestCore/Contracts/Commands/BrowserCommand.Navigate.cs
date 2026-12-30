using CrestCore.Application;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    // Windows goes back and forward with Alt and an arrow, as its browsers do.
    public static readonly BrowserCommand Back = new(Kinds.Back, name: "back", CommandSection.Navigate, title: "Back",
        symbol: "chevron.backward", summary: "Goes back to the page before.",
        button: new(CommandButtonView.HistoryStep, FoldPriority: 11),
        shortcuts: ElseOnWindows(Character("[", Command), Special(ShortcutSpecialKey.LeftArrow, Option)),
        alternates: [new(DevicePlatform.Mobile, Special(ShortcutSpecialKey.LeftArrow, Command))], actsOnPage: true,
        needs: [CommandNeed.BackEntry],
        agents: AgentAccess.Offered,
        perform: PageHistoryDirection.Back.Step);

    public static readonly BrowserCommand Forward = new(Kinds.Forward, name: "forward", CommandSection.Navigate,
        title: "Forward", symbol: "chevron.forward", summary: "Goes forward to the page after.",
        button: new(CommandButtonView.HistoryStep, FoldPriority: 10),
        shortcuts: ElseOnWindows(Character("]", Command), Special(ShortcutSpecialKey.RightArrow, Option)),
        alternates: [new(DevicePlatform.Mobile, Special(ShortcutSpecialKey.RightArrow, Command))], actsOnPage: true,
        needs: [CommandNeed.ForwardEntry],
        agents: AgentAccess.Offered,
        perform: PageHistoryDirection.Forward.Step);

    public static readonly BrowserCommand ReloadPage = new(Kinds.ReloadPage, name: "reloadPage", CommandSection.Navigate,
        title: "Reload Page", symbol: "arrow.clockwise", shortcuts: Everywhere(Character("r", Command)),
        needs: [CommandNeed.Reloadable], actsOnPage: true, standsInLayout: false,
        agents: AgentAccess.Offered,
        perform: turn => turn.Reload(page => new ReloadHostPage(page)));

    public static readonly BrowserCommand StopLoading = new(Kinds.StopLoading, name: "stopLoading", CommandSection.Navigate,
        title: "Stop Loading", symbol: "xmark.circle", shortcuts: Everywhere(Character(".", Command)),
        actsOnPage: true, standsInLayout: false,
        needs: [CommandNeed.Loading],
        agents: AgentAccess.Offered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new StopHostPage(page.Id));
        });

    // One button does both, so it reads and acts as whichever the page needs,
    // and neither of the two stands in a layout beside it.
    public static readonly BrowserCommand ReloadOrStop = new(Kinds.ReloadOrStop, name: "reloadOrStop",
        CommandSection.Navigate, title: "Reload or Stop", symbol: "arrow.clockwise", offersInPalette: false,
        offersInShortcuts: false, supportedOn: platform => platform.DrawsWindowLayout || platform.ArrangesByTouch, needs: [CommandNeed.Reloadable],
        actsOnPage: true, shortTitle: "Reload", summary: "Loads the page again, or stops it loading.",
        button: new(CommandButtonView.Reload, FoldPriority: 3), formerNames: ["reload"],
        standsFor: [ReloadPage, StopLoading], faced: place => new CommandFace(ReloadingOrStopping(place)),
        agents: AgentAccess.NotOffered,
        perform: turn => ReloadingOrStopping(turn.Place).Perform(turn));

    public static readonly BrowserCommand ReloadFromOrigin = new(Kinds.ReloadFromOrigin, name: "reloadFromOrigin",
        CommandSection.Navigate, title: "Reload from Origin", symbol: "arrow.trianglehead.2.clockwise.rotate.90",
        shortcuts: Everywhere(Character("r", Command | Shift)), needs: [CommandNeed.Reloadable], actsOnPage: true,
        formerNames: ["reloadIgnoringCache"],
        agents: AgentAccess.Offered,
        perform: turn => turn.Reload(page => new ReloadHostPageFromOrigin(page)));

    public static readonly BrowserCommand OpenLocation = new(Kinds.OpenLocation, name: "openLocation",
        CommandSection.Navigate, title: "Open Location", symbol: "magnifyingglass",
        shortcuts: Everywhere(Character("l", Command)), searchTerms: "change current tab url address focus",
        offersInPalette: false, whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true, managesPalette: true,
        withoutWindow: CommandReach.QuickWindow,
        // A locked Space's address stays its own.
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new OpenLocationPalette(
            turn.Place.IsShownSpaceLocked ? null : turn.Place.ShownTab?.Url ?? turn.Place.CommandPage?.Live.Url)));

    public static readonly BrowserCommand OpenFile = new(Kinds.OpenFile, name: "openFile", CommandSection.Navigate,
        title: "Open File", symbol: "folder", searchTerms: "open local file document html pdf archive webarchive mhtml",
        menuTitle: "Open File…", needs: [CommandNeed.Space, CommandNeed.WindowEngine(EngineCapability.LocalFiles)],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new OpenLocalFile()));

    #endregion

    #region Actions - Loading

    /// The one of the two the page needs now: a page that loads can stop.
    private static BrowserCommand ReloadingOrStopping(CommandPlace place) =>
        place.CommandPage is { Live.IsLoading: true } ? StopLoading : ReloadPage;

    #endregion
}
