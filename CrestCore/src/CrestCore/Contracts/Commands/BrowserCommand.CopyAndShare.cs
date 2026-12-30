using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand CopyPageLink = new(Kinds.CopyPageLink, name: "copyPageLink", CommandSection.CopyAndShare,
        title: "Copy Page Link", symbol: "link", shortcuts: Everywhere(Character("c", Command | Shift)),
        searchTerms: "copy url address clipboard", whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        needs: [CommandNeed.Document],
        summary: "Copies the page’s link, cleaned of trackers.",
        button: new(CommandButtonView.Plain, ShowsWithSite: true, GivesWayWhenNarrow: true), formerNames: ["copyLink"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage?.CopiedLink(turn.App) is { } link) turn.Request(new CopyLinkUrls([link]));
        });

    public static readonly BrowserCommand CopyPageLinkAsMarkdown = new(Kinds.CopyPageLinkAsMarkdown,
        name: "copyPageLinkAsMarkdown", CommandSection.CopyAndShare, title: "Copy Page Link as Markdown", symbol: "doc.on.clipboard",
        shortcuts: ElseOnWindows(Character("c", Command | Option | Shift), windows: null),
        searchTerms: "copy url address markdown clipboard", whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        needs: [CommandNeed.Document],
        formerNames: ["copyLinkAsMarkdown"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage?.CopiedLink(turn.App) is { } link) turn.Request(new CopyLinkMarkdown(link));
        });

    // Copies the page's title as it reads in the tab, without its address.
    public static readonly BrowserCommand CopyPageTitle = new(Kinds.CopyPageTitle, name: "copyPageTitle", CommandSection.CopyAndShare,
        title: "Copy Page Title", symbol: "textformat", searchTerms: "copy title name heading clipboard",
        needs: [CommandNeed.WebPage, CommandNeed.PageTitle], actsOnPage: true,
        formerNames: ["copyTitle"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { Live.Title: { } title }) turn.Request(new CopyPlainText(title));
        });

    // Shows the page's address as a code another device's camera reads, in
    // Site Controls.
    public static readonly BrowserCommand ShowPageQRCode = new(Kinds.ShowPageQRCode, name: "showPageQRCode", CommandSection.CopyAndShare,
        title: "Show QR Code", symbol: "qrcode", searchTerms: "qr code scan camera phone send link address",
        needs: [CommandNeed.WebPage], actsOnPage: true,
        formerNames: ["showQRCode"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page && page.CopiedLink(turn.App) is { } link) turn.Request(new ShowPageQrCode(page.Id, link));
        });

    public static readonly BrowserCommand SharePage = new(Kinds.SharePage, name: "sharePage", CommandSection.CopyAndShare,
        title: "Share Page", symbol: "square.and.arrow.up", menuTitle: "Share…",
        actsOnPage: true,
        needs: [CommandNeed.Document],
        shortTitle: "Share", summary: "Shares the page’s link, cleaned of trackers.", formerNames: ["share"],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page && page.CopiedLink(turn.App) is { } link) turn.Request(new ShareHostPage(page.Id, link));
        });

    // Windows captures a page on Ctrl+Shift+S, the key Windows uses for it.
    public static readonly BrowserCommand CapturePage = new(Kinds.CapturePage, name: "capturePage", CommandSection.CopyAndShare,
        title: "Capture Page", symbol: "camera", searchTerms: "screenshot snapshot region selection image clipboard",
        shortcuts: [
            new(DevicePlatform.Desktop, Character("2", Command | Shift)),
            new(DevicePlatform.Windows, Character("s", Command | Shift))
        ],
        requiredCapability: EngineCapability.ViewportCapture,
        supportedOn: platform => platform.SupportsPageCapture,
        needs: [CommandNeed.Capture], turns: CommandSwitch.Capture,
        whenPageUsesKeys: ShortcutPreference.UseBoth, actsOnPage: true,
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new TogglePageCapture(page.Id));
        });

    public static readonly BrowserCommand ExportPDF = new(Kinds.ExportPDF, name: "exportPDF", CommandSection.CopyAndShare,
        title: "Export as PDF", symbol: "doc.richtext", menuTitle: "Export as PDF…",
        actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.Pdf)],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new ExportPageAsPdf(page.Id));
        });

    public static readonly BrowserCommand SaveWebArchive = new(Kinds.SaveWebArchive, name: "saveWebArchive",
        CommandSection.CopyAndShare, title: "Save Web Archive", symbol: "square.and.arrow.down", menuTitle: "Save Web Archive…",
        actsOnPage: true,
        needs: [CommandNeed.Document, CommandNeed.Engine(EngineCapability.WebArchive)],
        agents: AgentAccess.NotOffered,
        perform: turn => {
            if (turn.Place.CommandPage is { } page) turn.Request(new SavePageAsWebArchive(page.Id));
        });

    #endregion
}
