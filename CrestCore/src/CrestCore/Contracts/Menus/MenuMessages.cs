using CrestCore.Application;

namespace CrestCore.Contracts;

/// A menu built by the core: the ordered rows a platform presents.
public sealed record MenuAnswer(IReadOnlyList<MenuRow> Rows);

/// Crest's rows in a page's context menu, which a platform places around its
/// engine's own rows: `Leading` ahead of them and `Trailing` after them, each
/// group set off by a separator. When `LeadsWithNewTab`, the engine's row that
/// opens the link in a new tab leads the menu, ahead of `Leading`.
public sealed record PageContentMenuAnswer(IReadOnlyList<MenuRow> Leading, IReadOnlyList<MenuRow> Trailing, bool LeadsWithNewTab);

/// What a window that picks by tapping shows of its picks: `Title` in the
/// Space's header, or `Count` alone where its words have no room, and `Rows`
/// across the bar in order, each an action or a submenu, off while it cannot
/// act.
public sealed record SelectionBarAnswer(MenuTitle Title, int Count, IReadOnlyList<MenuRow> Rows);

/// What the menu bar's row `Action` does now, and whether it can be chosen.
public sealed record AppMenuReading(AppMenuAction Action, bool CanChoose);

#region Rows

/// One row of a `MenuAnswer`: an action, toggle, submenu, informational note,
/// section header, or separator.
[ContractUnion(HasVisitor = true)]
public abstract record MenuRow;

/// An actionable menu row that performs `Choice` when selected. `Hint` says
/// more where the pointer rests on the row, such as a page's whole address.
public sealed record MenuActionRow(
    MenuTitle Title,
    MenuIcon Icon,
    MenuChoice Choice,
    bool IsEnabled = true,
    bool IsDestructive = false,
    KeyCombination? Keys = null,
    bool IsOptionAlternate = false,
    string? Hint = null) : MenuRow;

/// A checkable menu row whose state is `IsChecked` and that performs `Choice`
/// when toggled.
public sealed record MenuToggleRow(
    MenuTitle Title,
    MenuIcon Icon,
    MenuChoice Choice,
    bool IsChecked,
    bool IsEnabled = true,
    KeyCombination? Keys = null,
    bool IsOptionAlternate = false) : MenuRow;

/// A submenu row opening nested `Items`.
public sealed record MenuSubmenuRow(
    MenuTitle Title,
    MenuIcon Icon,
    IReadOnlyList<MenuRow> Items,
    bool IsEnabled = true) : MenuRow;

/// A non-interactive informational row with a title and icon, such as a
/// selection count header.
public sealed record MenuNoteRow(MenuTitle Title, MenuIcon Icon) : MenuRow;

/// A section heading grouping the rows below it.
public sealed record MenuSectionHeaderRow(MenuTitle Title) : MenuRow;

/// A visual divider between groups of rows.
public sealed record MenuSeparatorRow() : MenuRow;

#endregion

#region Icons

/// The icon drawn beside a menu row.
[ContractUnion(HasVisitor = true)]
public abstract record MenuIcon;

/// A monochrome SF Symbol icon.
public sealed record SymbolMenuIcon(string Symbol) : MenuIcon;

/// An SF Symbol icon tinted with a brand color, such as a group's.
public sealed record TintedSymbolMenuIcon(string Symbol, BrandColor Tint) : MenuIcon;

/// A folder as the sidebar draws it: its artwork in `Tint`, wearing the symbol
/// the person chose for it.
public sealed record FolderMenuIcon(string Symbol, BrandColor Tint) : MenuIcon;

/// A Space's crest rendered with its symbol and branding.
public sealed record SpaceCrestMenuIcon(string Symbol, SpaceBranding Branding) : MenuIcon {
    #region Variables

    /// Everything a drawing of the crest needs, worked out from `Branding` as a Space's own paint is.
    [Resolved]
    public SpacePaint Paint => Branding.Paint();

    #endregion
}

#endregion

#region Titles

/// A menu row's title, resolved directly into localized text in Swift and
/// English text in TypeScript when decoded from the wire.
[ContractUnion(ResolvesToText = true)]
public abstract record MenuTitle;

/// A plain title taken from a `MenuLabel`.
public sealed record MenuLabelTitle(MenuLabel Label) : MenuTitle;

/// A title taken from a `BrowserCommand`, preferring its `MenuTitle` over its
/// `Title`.
[LocalizedSource(nameof(BrowserCommand.MenuTitle), Fallback = nameof(BrowserCommand.Title))]
public sealed record MenuCommandTitle(BrowserCommand Command) : MenuTitle;

/// A counted title formatting a `MenuLabel` with `Count`.
public sealed record MenuCountTitle(MenuLabel Label, int Count) : MenuTitle;

/// A named title formatting a `MenuLabel` with `Argument`.
public sealed record MenuNamedTitle(MenuLabel Label, string Argument) : MenuTitle;

/// A title formatting a `MenuLabel` with another localized title, such as
/// "Open Page in %@" with an engine's name.
public sealed record MenuComposedTitle(MenuLabel Label, MenuTitle Argument) : MenuTitle;

/// A title formatting a two-part `MenuLabel` with a localized `First` and a
/// literal `Second`, such as a folder's section before its path.
public sealed record MenuPairTitle(MenuLabel Label, MenuTitle First, string Second) : MenuTitle;

/// A literal title supplied directly, such as a Space or folder name.
public sealed record MenuLiteralTitle(string Text) : MenuTitle;

/// A title naming a browsing engine.
[LocalizedSource(nameof(EngineKind.Title))]
public sealed record MenuEngineTitle(EngineKind Engine) : MenuTitle;

/// A title naming one of the menu bar's `ShortcutMenu`s.
public sealed record MenuShortcutMenuTitle(ShortcutMenu Menu) : MenuTitle;

/// A title naming who answers a command's keys while a page uses them too.
public sealed record MenuShortcutPreferenceTitle(ShortcutPreference Preference) : MenuTitle;

/// A title naming the choice that returns a site permission to Ask, such as
/// "Default (Block)" for automatic pop-ups.
[LocalizedSource(nameof(SitePermission.AskChoiceTitle))]
public sealed record MenuSitePermissionAskTitle(SitePermission Permission) : MenuTitle;

/// A title taken from a `SiteControlLabel`.
public sealed record MenuSiteControlLabelTitle(SiteControlLabel Label) : MenuTitle;

/// A title naming a Site Controls action, `SiteControlAction.Title`.
[LocalizedSource(nameof(SiteControlAction.Title))]
public sealed record MenuSiteControlActionTitle(SiteControlAction Action) : MenuTitle;

/// A title naming a Site Controls action where there is little room,
/// `SiteControlAction.ShortTitle`.
[LocalizedSource(nameof(SiteControlAction.ShortTitle))]
public sealed record MenuSiteControlActionShortTitle(SiteControlAction Action) : MenuTitle;

/// A title naming a group of Site Controls actions.
public sealed record MenuSiteControlGroupTitle(SiteControlActionGroup Group) : MenuTitle;

/// A title naming a full-page developer capture, `DeveloperCaptureAction.Title`.
[LocalizedSource(nameof(DeveloperCaptureAction.Title))]
public sealed record MenuDeveloperCaptureTitle(DeveloperCaptureAction Action) : MenuTitle;

/// A title naming a viewport preview, `DeveloperViewportPreset.Title`.
[LocalizedSource(nameof(DeveloperViewportPreset.Title))]
public sealed record MenuDeveloperViewportTitle(DeveloperViewportPreset Preset) : MenuTitle;

/// A title naming what a download's row does, `DownloadRowAction.Title`.
[LocalizedSource(nameof(DownloadRowAction.Title))]
public sealed record MenuDownloadActionTitle(DownloadRowAction Action) : MenuTitle;

/// A title naming where a finished download's file goes,
/// `DownloadDestination.Title`.
[LocalizedSource(nameof(DownloadDestination.Title))]
public sealed record MenuDownloadDestinationTitle(DownloadDestination Destination) : MenuTitle;

/// A title naming a utility list, `UtilitySurface.Title`.
[LocalizedSource(nameof(UtilitySurface.Title))]
public sealed record MenuUtilitySurfaceTitle(UtilitySurface Surface) : MenuTitle;

/// A title naming a view of the Library, `UtilitySurface.LibraryViewTitle`.
[LocalizedSource(nameof(UtilitySurface.LibraryViewTitle))]
public sealed record MenuLibraryViewTitle(UtilitySurface Surface) : MenuTitle;

#endregion

#region Choices

/// What choosing a menu row asks the core to do. Each case runs its own
/// behavior in the turn `ChooseMenuEntry` opens, after checking afresh that
/// the row it came from is still offered and enabled there.
[ContractUnion]
public abstract record MenuChoice {
    #region Abstract Methods

    /// Runs what choosing the row asks, in `turn`, or nothing when the row
    /// would no longer be offered or enabled.
    internal abstract void Perform(CommandTurn turn);

    #endregion
}

#endregion
