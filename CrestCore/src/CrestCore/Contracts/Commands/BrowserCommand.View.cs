using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    public static readonly BrowserCommand ToggleSidebar = new(Kinds.ToggleSidebar, name: "toggleSidebar",
        CommandSection.View, title: "Show or Hide Sidebar", symbol: "sidebar.left",
        shortcuts: Everywhere(Character("s", Command)), menuTitle: "Toggle Sidebar", paletteRest: 5,
        whenPageUsesKeys: ShortcutPreference.UseBoth,
        shortTitle: "Sidebar Button", summary: "Shows or hides the sidebar.",
        button: new(CommandButtonView.Plain, FoldPriority: 1, TrailingSymbol: "sidebar.right", KeepsWindowCorner: true),
        formerNames: ["sidebarButton"],
        tags: [CommandTag.Appearance],
        perform: turn => turn.Request(new ToggleSidebar()));

    /// Hides every side and bar of one window until the pointer reaches its
    /// edge, and brings them back as they were.
    public static readonly BrowserCommand TogglePageOnly = new(Kinds.TogglePageOnly, name: "togglePageOnly",
        CommandSection.View, title: "Show Page Only", symbol: "rectangle.dashed",
        shortcuts: [new(DevicePlatform.Desktop, Character("p", Command | Control))], menuTitle: "Page Only",
        searchTerms: "page only focus hide chrome bars sidebar distraction", whenPageUsesKeys: ShortcutPreference.UseBoth,
        supportedOn: platform => platform.SupportsLayoutEditor,
        tags: [CommandTag.Appearance],
        perform: turn => turn.Request(new TogglePageOnly()));

    /// Opens the layout editor over the window, where a person arranges the
    /// chrome every window wears.
    public static readonly BrowserCommand CustomizeLayout = new(Kinds.CustomizeLayout, name: "customizeLayout",
        CommandSection.View, title: "Customize Layout", symbol: "rectangle.3.group", menuTitle: "Customize Layout…",
        searchTerms: "layout edit arrange toolbar sidebar side address bar top tab strip buttons pins corners spacing customize chrome rearrange",
        supportedOn: platform => platform.SupportsLayoutEditor,
        tags: [CommandTag.Appearance],
        perform: turn => turn.Request(new PresentLayoutEditor()));

    #endregion
}
