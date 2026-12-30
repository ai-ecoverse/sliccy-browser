using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    // Closes whichever of the Library's lists is open, not only its own.
    public static readonly BrowserCommand ToggleLibrary = new(Kinds.ToggleLibrary, name: "toggleLibrary",
        CommandSection.Library, title: "Library", symbol: "books.vertical", turns: CommandSwitch.Library, offersInPalette: false,
        offersInShortcuts: false, supportedOn: platform => platform.DrawsWindowLayout || platform.ArrangesByTouch,
        summary: "Opens the Library: this Space’s archive, history and downloads.",
        button: new(CommandButtonView.Library, OpensLibrary: true), formerNames: ["library"],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleLibrary()));

    // Ctrl+Y is Redo on Windows, which shows history on Ctrl+H.
    public static readonly BrowserCommand ShowHistory = new(Kinds.ShowHistory, name: "showHistory", CommandSection.Library,
        title: "Show History", symbol: "clock.arrow.circlepath", turns: CommandSwitch.History,
        shortcuts: ElseOnWindows(Character("y", Command), Character("h", Command)),
        searchTerms: "visited pages history", paletteRest: 3, whenPageUsesKeys: ShortcutPreference.UseBoth,
        shortTitle: "History", summary: "Opens this Space’s history.",
        button: new(CommandButtonView.Plain, OpensLibrary: true), formerNames: ["history"],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleUtility(UtilitySurface.History)));

    public static readonly BrowserCommand ShowArchive = new(Kinds.ShowArchive, name: "showArchive", CommandSection.Library,
        title: "Show Archive", symbol: "archivebox", turns: CommandSwitch.Archive, searchTerms: "closed tabs archive", needs: [CommandNeed.Space],
        shortTitle: "Archive", summary: "Opens this Space’s archive of closed tabs.",
        button: new(CommandButtonView.Plain, OpensLibrary: true), formerNames: ["archive"],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleUtility(UtilitySurface.Archive)));

    public static readonly BrowserCommand ShowDownloads = new(Kinds.ShowDownloads, name: "showDownloads",
        CommandSection.Library, title: "Show Downloads", symbol: "arrow.down.circle", turns: CommandSwitch.Downloads,
        shortcuts: ElseOnWindows(Character("j", Command | Shift), Character("j", Command)),
        searchTerms: "download files transfers", paletteRest: 4, whenPageUsesKeys: ShortcutPreference.UseBoth,
        shortTitle: "Downloads", summary: "Opens your downloads in the Library. New files gather on it.",
        button: new(CommandButtonView.Downloads, OpensLibrary: true), formerNames: ["downloads"],
        needs: [CommandNeed.WindowEngine(EngineCapability.Downloads)],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleUtility(UtilitySurface.Downloads)));

    #endregion
}
