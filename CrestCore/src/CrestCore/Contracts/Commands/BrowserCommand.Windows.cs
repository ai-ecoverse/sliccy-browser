using CrestCore.Application;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand NewWindow = new(Kinds.NewWindow, name: "newWindow", CommandSection.Windows,
        title: "New Window", symbol: "macwindow.badge.plus", shortcuts: Everywhere(Character("n", Command)), paletteRest: 1,
        reservedFromPages: true, withoutWindow: CommandReach.Anywhere, needsSeveralWindows: true,
        agents: AgentAccess.AsksEachTime,
        perform: turn => turn.Request(new OpenNormalWindow(turn.Place.ShownSpace?.Id, InitialUrl: null)));

    public static readonly BrowserCommand NewBlankWindow = new(Kinds.NewBlankWindow, name: "newBlankWindow",
        CommandSection.Windows, title: "New Blank Window", symbol: "macwindow.badge.plus",
        shortcuts: [new(DevicePlatform.Desktop, Character("n", Command | Option))],
        searchTerms: "temporary disposable unsynced window",
        supportedOn: platform => platform.SupportsBlankWindows,
        needs: [CommandNeed.Space, CommandNeed.NotPrivate, CommandNeed.Unlocked], reservedFromPages: true,
        agents: AgentAccess.AsksEachTime,
        perform: turn => {
            if (turn.Place.ShownSpace is { } space) turn.Request(new OpenBlankWindow(space.Id));
        });

    // The Mac moves the Quick Window one modifier up to make room for the blank window.
    public static readonly BrowserCommand NewQuickWindow = new(Kinds.NewQuickWindow, name: "newQuickWindow",
        CommandSection.Windows, title: "New Quick Window", symbol: "macwindow.badge.plus",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("n", Command | Option | Shift)),
            new(DevicePlatform.Mobile, Character("n", Command | Option))
        ],
        searchTerms: "little arc quick lookup",
        // An iPhone or iPad opens links in one, and has no field in it to type into.
        supportedOn: platform => platform.Palette.OffersQuickWindowOpening,
        needs: [CommandNeed.Space], reservedFromPages: true, withoutWindow: CommandReach.Anywhere,
        agents: AgentAccess.AsksEachTime,
        perform: turn => turn.Request(new OpenQuickWindow(turn.Place.ShownSpace?.Id, InitialUrl: null)));

    public static readonly BrowserCommand NewPrivateWindow = new(Kinds.NewPrivateWindow, name: "newPrivateWindow",
        CommandSection.Windows, title: "New Private Window", symbol: "eyeglasses",
        shortcuts: Everywhere(Character("n", Command | Shift)), searchTerms: "incognito private browsing",
        reservedFromPages: true, withoutWindow: CommandReach.PrivateWindow, faced: PrivateBrowsingFace,
        tags: [CommandTag.Privacy],
        agents: AgentAccess.AsksEachTime,
        perform: turn => turn.Request(new OpenPrivateWindow(InitialUrl: null)));

    public static readonly BrowserCommand CloseWindow = new(Kinds.CloseWindow, name: "closeWindow", CommandSection.Windows,
        title: "Close Window", symbol: "xmark.rectangle", shortcuts: Everywhere(Character("w", Command | Shift)),
        reservedFromPages: true, withoutWindow: CommandReach.OwnWindow, needsSeveralWindows: true,
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new CloseHostWindow()));

    #endregion

    #region Actions - Faces

    /// Where a window browses privately in place, the command goes there and
    /// comes back.
    private static CommandFace? PrivateBrowsingFace(CommandPlace place) => !place.App.Device.Platform.BrowsesPrivatelyInPlace ? null
        : new(new MenuLabelTitle(place.IsPrivate ? MenuLabel.LeavePrivateBrowsing : MenuLabel.PrivateBrowsing), NewPrivateWindow.Symbol, place.IsPrivate);

    #endregion
}
