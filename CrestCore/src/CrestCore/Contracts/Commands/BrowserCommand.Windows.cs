using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand NewWindow = new(Kinds.NewWindow, name: "newWindow", CommandSection.Windows,
        title: "New Window", symbol: "macwindow.badge.plus", shortcuts: Everywhere(Character("n", Command)), paletteRest: 1,
        reservedFromPages: true, runsWithoutWindow: true,
        perform: turn => turn.Request(new OpenNormalWindow(turn.Place.ShownSpace?.Id, InitialUrl: null)));

    public static readonly BrowserCommand NewBlankWindow = new(Kinds.NewBlankWindow, name: "newBlankWindow",
        CommandSection.Windows, title: "New Blank Window", symbol: "macwindow.badge.plus",
        shortcuts: [new(DevicePlatform.Desktop, Character("n", Command | Option))],
        searchTerms: "temporary disposable unsynced window",
        supportedOn: platform => platform.SupportsBlankWindows,
        needs: [CommandNeed.Space, CommandNeed.NotPrivate, CommandNeed.Unlocked], reservedFromPages: true,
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
        needs: [CommandNeed.Space], reservedFromPages: true, runsWithoutWindow: true,
        perform: turn => turn.Request(new OpenQuickWindow(turn.Place.ShownSpace?.Id, InitialUrl: null)));

    public static readonly BrowserCommand NewPrivateWindow = new(Kinds.NewPrivateWindow, name: "newPrivateWindow",
        CommandSection.Windows, title: "New Private Window", symbol: "eyeglasses",
        shortcuts: Everywhere(Character("n", Command | Shift)), searchTerms: "incognito private browsing",
        reservedFromPages: true, runsWithoutWindow: true,
        tags: [CommandTag.Privacy],
        perform: turn => turn.Request(new OpenPrivateWindow(InitialUrl: null)));

    public static readonly BrowserCommand CloseWindow = new(Kinds.CloseWindow, name: "closeWindow", CommandSection.Windows,
        title: "Close Window", symbol: "xmark.rectangle", shortcuts: Everywhere(Character("w", Command | Shift)),
        reservedFromPages: true, runsWithoutWindow: true,
        perform: turn => turn.Request(new CloseHostWindow()));

    #endregion
}
