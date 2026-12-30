using CrestCore.Application;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand ToggleSidebar = new(Kinds.ToggleSidebar, name: "toggleSidebar",
        CommandSection.View, title: "Show or Hide Sidebar", symbol: "sidebar.left", needs: [CommandNeed.SidebarInLayout], faced: SidebarFace,
        shortcuts: Everywhere(Character("s", Command)), menuTitle: "Toggle Sidebar", paletteRest: 5,
        whenPageUsesKeys: ShortcutPreference.UseBoth,
        shortTitle: "Sidebar Button", summary: "Shows or hides the sidebar.",
        button: new(CommandButtonView.Plain, FoldPriority: 1, TrailingSymbol: "sidebar.right", KeepsWindowCorner: true),
        formerNames: ["sidebarButton"],
        tags: [CommandTag.Appearance],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new ToggleSidebar()));

    /// Hides every side and bar of one window until the pointer reaches its
    /// edge, and brings them back as they were.
    public static readonly BrowserCommand TogglePageOnly = new(Kinds.TogglePageOnly, name: "togglePageOnly",
        CommandSection.View, title: "Show Page Only", symbol: "rectangle.dashed", turns: CommandSwitch.PageOnly,
        shortcuts: [new(DevicePlatform.Desktop, Character("p", Command | Control))], menuTitle: "Page Only",
        searchTerms: "page only focus hide chrome bars sidebar distraction", whenPageUsesKeys: ShortcutPreference.UseBoth,
        supportedOn: platform => platform.SupportsLayoutEditor,
        tags: [CommandTag.Appearance],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new TogglePageOnly()));

    /// Opens the layout editor over the window, where a person arranges the
    /// chrome every window wears.
    public static readonly BrowserCommand CustomizeLayout = new(Kinds.CustomizeLayout, name: "customizeLayout",
        CommandSection.View, title: "Customize Layout", symbol: "rectangle.3.group", turns: CommandSwitch.LayoutEditor, menuTitle: "Customize Layout…",
        searchTerms: "layout edit arrange toolbar sidebar side address bar top tab strip buttons pins corners spacing customize chrome rearrange",
        supportedOn: platform => platform.SupportsLayoutEditor, withoutWindow: CommandReach.BringsWindow,
        tags: [CommandTag.Appearance],
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new PresentLayoutEditor()));

    #endregion

    #region Actions - Faces

    /// What toggling the sidebar does now: hides one beside the page, and docks
    /// one put away or floating, which a touch window only shows, since it
    /// chooses where.
    private static CommandFace? SidebarFace(CommandPlace place) => place.IsOn(CommandSwitch.Sidebar) is not { } isOn ? null
        : new(new MenuLabelTitle(isOn ? MenuLabel.HideSidebar : place.App.Device.Platform.ArrangesByTouch ? MenuLabel.ShowSidebar : MenuLabel.DockSidebar), ToggleSidebar.Symbol, isOn);

    #endregion
}
