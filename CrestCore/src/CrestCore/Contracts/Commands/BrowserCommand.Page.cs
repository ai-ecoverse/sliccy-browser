using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand FindInPage = new(Kinds.FindInPage, name: "findInPage", CommandSection.Page,
        title: "Find in Page", symbol: "text.magnifyingglass", shortcuts: Everywhere(Character("f", Command)),
        whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        needs: [CommandNeed.Findable],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new PresentFindInPage(turn.Place.CommandPageId)));

    // The Mac steps through matches from its menus, and Windows with F3, as its
    // browsers do; iPad has neither.
    public static readonly BrowserCommand FindNext = new(Kinds.FindNext, name: "findNext", CommandSection.Page,
        title: "Find Next", symbol: "arrow.down", searchTerms: "next match search again",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("g", Command)),
            new(DevicePlatform.Windows, Special(ShortcutSpecialKey.F3, ShortcutModifiers.None))
        ],
        needs: [CommandNeed.WebPage, CommandNeed.Engine(EngineCapability.Find), CommandNeed.Finding],
        actsOnPage: true, waitsInPaletteUntilAvailable: true, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new FindNextInPage(page.Id));
        });

    public static readonly BrowserCommand FindPrevious = new(Kinds.FindPrevious, name: "findPrevious", CommandSection.Page,
        title: "Find Previous", symbol: "arrow.up", searchTerms: "previous match search again back",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("g", Command | Shift)),
            new(DevicePlatform.Windows, Special(ShortcutSpecialKey.F3, Shift))
        ],
        needs: [CommandNeed.WebPage, CommandNeed.Engine(EngineCapability.Find), CommandNeed.Finding],
        actsOnPage: true, waitsInPaletteUntilAvailable: true, repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new FindPreviousInPage(page.Id));
        });

    // Windows keyboards type + with Shift, so Windows zooms in on Ctrl and =, as its browsers do.
    public static readonly BrowserCommand ZoomIn = new(Kinds.ZoomIn, name: "zoomIn", CommandSection.Page, title: "Zoom In",
        symbol: "plus.magnifyingglass", shortcuts: ElseOnWindows(Character("+", Command), Character("=", Command)),
        // Plus is typed with Shift on the key that types =, and either half of that press zooms.
        alternates: [
            new(DevicePlatform.Desktop, Character("=", Command)), new(DevicePlatform.Desktop, Character("=", Command | Shift)),
            new(DevicePlatform.Desktop, Character("+", Command | Shift)), new(DevicePlatform.Windows, Character("=", Command | Shift)),
            new(DevicePlatform.Windows, Special(ShortcutSpecialKey.KeypadPlus, Command))
        ],
        actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.Zoom), CommandNeed.OwnZoom,
            CommandNeed.ZoomRoom(PageZoomStep.In)],
        repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: PageZoomStep.In.Apply);

    public static readonly BrowserCommand ZoomOut = new(Kinds.ZoomOut, name: "zoomOut", CommandSection.Page,
        title: "Zoom Out", symbol: "minus.magnifyingglass", shortcuts: Everywhere(Character("-", Command)),
        alternates: [new(DevicePlatform.Windows, Special(ShortcutSpecialKey.KeypadMinus, Command))],
        actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.Zoom), CommandNeed.OwnZoom,
            CommandNeed.ZoomRoom(PageZoomStep.Out)],
        repeatsWhileHeld: true,
        agents: AgentAccess.NotOffered,
        perform: PageZoomStep.Out.Apply);

    public static readonly BrowserCommand ActualSize = new(Kinds.ActualSize, name: "actualSize", CommandSection.Page,
        title: "Actual Size", symbol: "1.magnifyingglass", shortcuts: Everywhere(Character("0", Command)),
        alternates: [new(DevicePlatform.Windows, Special(ShortcutSpecialKey.KeypadZero, Command))],
        searchTerms: "reset zoom zero", actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.Zoom), CommandNeed.OwnZoom],
        agents: AgentAccess.NotOffered,
        perform: PageZoomStep.Reset.Apply);

    public static readonly BrowserCommand ToggleReaderMode = new(Kinds.ToggleReaderMode, name: "toggleReaderMode",
        CommandSection.Page, title: "Show or Hide Reader", symbol: "doc.plaintext", searchTerms: "reader reading mode",
        requiredCapability: EngineCapability.Reader, actsOnPage: true,
        needs: [CommandNeed.ShownEngine(EngineCapability.Reader), CommandNeed.Reader],
        pageToggle: (platform, page, _) => {
            if (page is null && !platform.Pages.RequiresReaderFacts) return null;
            var state = ReaderModeState.Of(page);
            return new(state.ActionLabel, state.Symbol, state.IsActive, page?.CanToggleReaderMode == true);
        },
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.ShownPage is { HasDocument: true } page) turn.Request(new ToggleReaderMode(page.Id));
        });

    public static readonly BrowserCommand ToggleTranslationToolbar = new(Kinds.ToggleTranslationToolbar,
        name: "toggleTranslationToolbar", CommandSection.Page, title: "Show or Hide Translation Toolbar", symbol: "translate",
        shortcuts: Everywhere(Character("l", Command | Shift)), searchTerms: "translate translation language toolbar show hide",
        menuTitle: "Show Translation Toolbar", requiredCapability: EngineCapability.Translation,
        whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.ShownEngine(EngineCapability.Translation), CommandNeed.ReaderClosed, CommandNeed.ToolbarRoom],
        turns: CommandSwitch.TranslationToolbar,
        formerNames: ["showTranslationControls"],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleTranslationToolbar()));

    public static readonly BrowserCommand PrintPage = new(Kinds.PrintPage, name: "printPage", CommandSection.Page,
        title: "Print Page", symbol: "printer", shortcuts: Everywhere(Character("p", Command)), menuTitle: "Print…",
        whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.Print)],
        formerNames: ["print"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new PrintHostPage(page.Id));
        });

    // Shows what the page's site may do and what it keeps.
    public static readonly BrowserCommand ShowSiteControls = new(Kinds.ShowSiteControls, name: "showSiteControls",
        CommandSection.Page, title: "Site Controls", symbol: "slider.horizontal.3", offersInPalette: false,
        offersInShortcuts: false, supportedOn: platform => platform.DrawsWindowLayout, needs: [CommandNeed.Address],
        actsOnPage: true, summary: "The site’s permissions, identity and passwords.",
        button: new(CommandButtonView.SiteControls, FoldPriority: 0, ShowsWithSite: true), formerNames: ["siteControls"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPageId is { } pageId) turn.Request(new PresentSiteControls(pageId));
        });

    #endregion
}
