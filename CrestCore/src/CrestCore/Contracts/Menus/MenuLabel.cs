namespace CrestCore.Contracts;

/// Localized text sources for menu rows built by the core, each the Mac's
/// English for its row. A label is plain English, a whole-number format
/// spelling `%lld` once, a text format spelling `%@` once, or a two-text
/// format spelling `%@` twice. A label travels as its index in `All`, so
/// `All` is append-only.
public sealed class MenuLabel {
    #region Static Variables

    private const string CountPlaceholder = "%lld";
    private const string TextPlaceholder = "%@";

    public static readonly MenuLabel StopSharing = new(
        name: "stopSharing",
        text: "Stop Sharing",
        textComment: "Stops the tab sharing a tab takes part in.");
    public static readonly MenuLabel CopyLinkUrl = new(name: "copyLinkUrl", text: "Copy Link URL");
    public static readonly MenuLabel PinTab = new(name: "pinTab", text: "Pin Tab");
    public static readonly MenuLabel PinTabs = new(name: "pinTabs", text: "Pin %lld Tabs");
    public static readonly MenuLabel TabsSelected = new(name: "tabsSelected", text: "%lld tabs selected");
    public static readonly MenuLabel DeleteSpace = new(name: "deleteSpace", text: "Delete “%@”…");

    // A tab's menu.
    public static readonly MenuLabel RenameTab = new(name: "renameTab", text: "Rename Tab…");
    public static readonly MenuLabel EditTab = new(name: "editTab", text: "Edit Tab");
    public static readonly MenuLabel ReplaceWithCurrentUrl = new(name: "replaceWithCurrentUrl", text: "Replace with Current URL");
    public static readonly MenuLabel ReturnToSavedUrl = new(name: "returnToSavedUrl", text: "Return to Saved URL");
    public static readonly MenuLabel EditUrl = new(name: "editUrl", text: "Edit URL…");
    public static readonly MenuLabel PullNewIcon = new(name: "pullNewIcon", text: "Pull New Icon");
    public static readonly MenuLabel ClearIcon = new(name: "clearIcon", text: "Clear Icon");
    public static readonly MenuLabel ChangeIcon = new(name: "changeIcon", text: "Change Icon…");
    public static readonly MenuLabel UnpinTab = new(name: "unpinTab", text: "Unpin Tab");
    public static readonly MenuLabel UnsaveTab = new(name: "unsaveTab", text: "Unsave Tab");
    public static readonly MenuLabel SaveTab = new(name: "saveTab", text: "Save Tab");
    public static readonly MenuLabel AddToGroup = new(name: "addToGroup", text: "Add to Group");
    public static readonly MenuLabel NewGroup = new(name: "newGroup", text: "New Group");
    public static readonly MenuLabel AddToCurrentTabsFolder = new(
        name: "addToCurrentTabsFolder",
        text: "Add to Current Tabs Folder");
    public static readonly MenuLabel NewFolder = new(name: "newFolder", text: "New Folder");
    public static readonly MenuLabel RemoveFromFolder = new(name: "removeFromFolder", text: "Remove from Folder");
    public static readonly MenuLabel RemoveFromGroup = new(name: "removeFromGroup", text: "Remove from Group");
    public static readonly MenuLabel SaveInFolder = new(name: "saveInFolder", text: "Save in Folder");
    public static readonly MenuLabel SavedTabs = new(name: "savedTabs", text: "Saved Tabs");
    public static readonly MenuLabel MoveToCurrentTabs = new(name: "moveToCurrentTabs", text: "Move to Current Tabs");
    public static readonly MenuLabel MoveToSpace = new(name: "moveToSpace", text: "Move to Space");
    public static readonly MenuLabel SplitWithCurrentTab = new(name: "splitWithCurrentTab", text: "Split with Current Tab");
    public static readonly MenuLabel MoveLeft = new(name: "moveLeft", text: "Move Left");
    public static readonly MenuLabel MoveRight = new(name: "moveRight", text: "Move Right");
    public static readonly MenuLabel RemoveFromSplit = new(name: "removeFromSplit", text: "Remove from Split");
    public static readonly MenuLabel KeepLoaded = new(name: "keepLoaded", text: "Keep Loaded");
    public static readonly MenuLabel StopKeepingLoaded = new(name: "stopKeepingLoaded", text: "Stop Keeping Loaded");
    public static readonly MenuLabel UnloadTab = new(name: "unloadTab", text: "Unload Tab");
    public static readonly MenuLabel CloseTab = new(name: "closeTab", text: "Close Tab");
    public static readonly MenuLabel DuplicateTab = new(name: "duplicateTab", text: "Duplicate Tab");
    public static readonly MenuLabel DeleteTab = new(name: "deleteTab", text: "Delete Tab");
    public static readonly MenuLabel AddToSelection = new(name: "addToSelection", text: "Add to Selection");
    public static readonly MenuLabel SelectAllTabs = new(name: "selectAllTabs", text: "Select All Tabs");

    // A folder's or group's menu.
    public static readonly MenuLabel NewNestedFolder = new(name: "newNestedFolder", text: "New Nested Folder");
    public static readonly MenuLabel RenameFolder = new(name: "renameFolder", text: "Rename Folder");
    public static readonly MenuLabel RenameGroup = new(name: "renameGroup", text: "Rename Group");
    public static readonly MenuLabel FolderIcon = new(name: "folderIcon", text: "Folder Icon…");
    public static readonly MenuLabel FolderColor = new(name: "folderColor", text: "Folder Color…");
    public static readonly MenuLabel GroupColor = new(name: "groupColor", text: "Group Color…");
    public static readonly MenuLabel ConvertToGroup = new(name: "convertToGroup", text: "Convert to Group");
    public static readonly MenuLabel ConvertToFolder = new(name: "convertToFolder", text: "Convert to Folder");
    public static readonly MenuLabel MoveToSavedTabs = new(name: "moveToSavedTabs", text: "Move to Saved Tabs");
    public static readonly MenuLabel MoveToSavedTabsAsFolder = new(
        name: "moveToSavedTabsAsFolder",
        text: "Move to Saved Tabs as Folder");
    public static readonly MenuLabel MoveToFolder = new(name: "moveToFolder", text: "Move to Folder");
    public static readonly MenuLabel TopLevel = new(name: "topLevel", text: "Top Level");
    public static readonly MenuLabel CurrentTabs = new(name: "currentTabs", text: "Current Tabs");
    public static readonly MenuLabel FolderPath = new(
        name: "folderPath",
        text: "%@ › %@",
        textComment: "A folder in a menu: the section that holds it, then the folders around it and its name.");
    public static readonly MenuLabel ArchiveTabs = new(name: "archiveTabs", text: "Archive Tabs");
    public static readonly MenuLabel UnloadAllTabs = new(name: "unloadAllTabs", text: "Unload All Tabs");
    public static readonly MenuLabel DeleteFolder = new(name: "deleteFolder", text: "Delete Folder");
    public static readonly MenuLabel Ungroup = new(name: "ungroup", text: "Ungroup");
    public static readonly MenuLabel SelectAllItems = new(name: "selectAllItems", text: "Select All Items");

    // The menu of a selection of tabs and folders.
    public static readonly MenuLabel ItemsSelected = new(name: "itemsSelected", text: "%lld items selected");
    public static readonly MenuLabel CopyLinkUrls = new(name: "copyLinkUrls", text: "Copy Link URLs");
    public static readonly MenuLabel UnpinTabs = new(name: "unpinTabs", text: "Unpin %lld Tabs");
    public static readonly MenuLabel SaveTabs = new(name: "saveTabs", text: "Save %lld Tabs");
    public static readonly MenuLabel UnsaveTabs = new(name: "unsaveTabs", text: "Unsave %lld Tabs");
    public static readonly MenuLabel MoveToGroup = new(name: "moveToGroup", text: "Move to Group");
    public static readonly MenuLabel NewCurrentTabsFolder = new(name: "newCurrentTabsFolder", text: "New Current Tabs Folder");
    public static readonly MenuLabel NewSavedFolder = new(name: "newSavedFolder", text: "New Saved Folder");
    public static readonly MenuLabel CombineInSplitView = new(name: "combineInSplitView", text: "Combine in Split View");
    public static readonly MenuLabel SeparateSelectedSplits = new(name: "separateSelectedSplits", text: "Separate Selected Splits");
    public static readonly MenuLabel KeepPagesLoaded = new(name: "keepPagesLoaded", text: "Keep Pages Loaded");
    public static readonly MenuLabel StopKeepingPagesLoaded = new(
        name: "stopKeepingPagesLoaded",
        text: "Stop Keeping Pages Loaded");
    public static readonly MenuLabel DuplicateTabs = new(name: "duplicateTabs", text: "Duplicate %lld Tabs");
    public static readonly MenuLabel UnloadPages = new(name: "unloadPages", text: "Unload %lld Pages");
    public static readonly MenuLabel ArchiveSelectedTabs = new(name: "archiveSelectedTabs", text: "Archive Selected Tabs");
    public static readonly MenuLabel DeleteTabs = new(name: "deleteTabs", text: "Delete %lld Tabs");
    public static readonly MenuLabel DeselectAll = new(name: "deselectAll", text: "Deselect All");

    // A split's menu.
    public static readonly MenuLabel RenameSplitView = new(name: "renameSplitView", text: "Rename Split View…");
    public static readonly MenuLabel ChangeColor = new(name: "changeColor", text: "Change Color…");
    public static readonly MenuLabel SeparateAllTabs = new(name: "separateAllTabs", text: "Separate All Tabs");
    public static readonly MenuLabel CloseSplit = new(name: "closeSplit", text: "Close Split");

    // A Space's header and the sidebar's empty area (BrowserSpaceHeaderActionsMenu,
    // SidebarBackgroundMenu).
    public static readonly MenuLabel TidyOpenTabs = new(name: "tidyOpenTabs", text: "Tidy Open Tabs");
    public static readonly MenuLabel PasswordsOffInPrivateBrowsing = new(
        name: "passwordsOffInPrivateBrowsing",
        text: "Passwords Off in Private Browsing");
    public static readonly MenuLabel Passwords = new(name: "passwords", text: "Passwords");
    public static readonly MenuLabel PrivateBrowsing = new(name: "privateBrowsing", text: "Private Browsing");
    public static readonly MenuLabel LeavePrivateBrowsing = new(name: "leavePrivateBrowsing", text: "Leave Private Browsing");
    public static readonly MenuLabel OpenInPrivateBrowsing = new(name: "openInPrivateBrowsing", text: "Open in Private Browsing");
    public static readonly MenuLabel ClosePrivateTabs = new(name: "closePrivateTabs", text: "Close Private Tabs");
    public static readonly MenuLabel Settings = new(name: "settings", text: "Settings");
    public static readonly MenuLabel EditSpace = new(name: "editSpace", text: "Edit Space…");
    public static readonly MenuLabel NewSpace = new(name: "newSpace", text: "New Space…");
    public static readonly MenuLabel NewSubSpace = new(name: "newSubSpace", text: "New Sub-Space");

    // A Space's menus in Settings (SpaceSettingsMenu, SpacePageMenu, SpaceGroupCrestMenu).
    public static readonly MenuLabel Rename = new(name: "rename", text: "Rename");
    public static readonly MenuLabel EditCrest = new(name: "editCrest", text: "Edit Crest…");
    public static readonly MenuLabel MoveUp = new(name: "moveUp", text: "Move Up");
    public static readonly MenuLabel MoveDown = new(name: "moveDown", text: "Move Down");
    public static readonly MenuLabel SeparateFromSpace = new(name: "separateFromSpace", text: "Separate from “%@”…");
    public static readonly MenuLabel MakeSubSpaceOf = new(name: "makeSubSpaceOf", text: "Make Sub-Space of");
    public static readonly MenuLabel LockSpace = new(name: "lockSpace", text: "Lock Space");
    public static readonly MenuLabel DeleteSpaceAndSubSpaces = new(
        name: "deleteSpaceAndSubSpaces",
        text: "Delete “%@” and Its Sub-Spaces…");
    public static readonly MenuLabel ResetAppearance = new(name: "resetAppearance", text: "Reset Appearance");
    public static readonly MenuLabel ArtworkCredits = new(name: "artworkCredits", text: "Artwork Credits");

    // A shortcut's row in Settings (BrowserShortcutList, BrowserShortcutRowMenu).
    public static readonly MenuLabel ClearShortcut = new(name: "clearShortcut", text: "Clear Shortcut");
    public static readonly MenuLabel ResetToDefault = new(name: "resetToDefault", text: "Reset to Default");
    public static readonly MenuLabel WhenWebsiteUsesTheseKeys = new(
        name: "whenWebsiteUsesTheseKeys",
        text: "When a Website Uses These Keys");
    public static readonly MenuLabel ChangeOneNumber = new(name: "changeOneNumber", text: "Change One Number");
    public static readonly MenuLabel RepeatWhileHeld = new(name: "repeatWhileHeld", text: "Repeat While Held");

    // A site's permissions (BrowserSitePermissionRecordRow, SiteControlsPermissionsPage).
    public static readonly MenuLabel Ask = new(name: "ask", text: "Ask");
    public static readonly MenuLabel Allow = new(name: "allow", text: "Allow");
    public static readonly MenuLabel Block = new(name: "block", text: "Block");
    public static readonly MenuLabel AskAgain = new(name: "askAgain", text: "Ask Again");
    public static readonly MenuLabel UseAppSettings = new(name: "useAppSettings", text: "Use App Settings");

    // A site's stored data (BrowserWebsiteDataRow) and a Space of the setup (BrowserSetupSpacesPage).
    public static readonly MenuLabel Remove = new(name: "remove", text: "Remove");
    public static readonly MenuLabel RemoveSpace = new(name: "removeSpace", text: "Remove Space");

    // A page's back and forward history (BrowserNavigationHistoryMenuTriggerView,
    // BrowserSidebarNavigationControl).
    public static readonly MenuLabel NoEarlierPages = new(name: "noEarlierPages", text: "No Earlier Pages");
    public static readonly MenuLabel NoLaterPages = new(name: "noLaterPages", text: "No Later Pages");
    public static readonly MenuLabel ShowFullHistory = new(name: "showFullHistory", text: "Show Full History");

    // An extension's toolbar action (ChromiumExtensionStore.presentMenu).
    public static readonly MenuLabel OpenSidePanel = new(name: "openSidePanel", text: "Open Side Panel");
    public static readonly MenuLabel CloseSidePanel = new(name: "closeSidePanel", text: "Close Side Panel");
    public static readonly MenuLabel ExtensionSettings = new(name: "extensionSettings", text: "Extension Settings…");
    public static readonly MenuLabel PinToToolbar = new(name: "pinToToolbar", text: "Pin to Toolbar");
    public static readonly MenuLabel UnpinFromToolbar = new(name: "unpinFromToolbar", text: "Unpin from Toolbar");
    public static readonly MenuLabel DisableExtension = new(name: "disableExtension", text: "Disable Extension");
    public static readonly MenuLabel EnableExtension = new(name: "enableExtension", text: "Enable Extension");
    public static readonly MenuLabel ManageExtension = new(name: "manageExtension", text: "Manage Extension…");
    public static readonly MenuLabel ManageExtensions = new(name: "manageExtensions", text: "Manage Extensions…");
    public static readonly MenuLabel ViewOnChromeWebStore = new(name: "viewOnChromeWebStore", text: "View on Chrome Web Store");
    public static readonly MenuLabel RemoveExtension = new(name: "removeExtension", text: "Remove Extension…");

    // The menu bar's own rows (AppMenuAction, StandardMenuAction).
    public static readonly MenuLabel AboutCrest = new(name: "aboutCrest", text: "About Crest");
    public static readonly MenuLabel CheckForUpdates = new(name: "checkForUpdates", text: "Check for Updates…");
    public static readonly MenuLabel SettingsEllipsis = new(name: "settingsEllipsis", text: "Settings…");
    public static readonly MenuLabel StopAllAgents = new(name: "stopAllAgents", text: "Stop All Agents");
    public static readonly MenuLabel GettingStartedWithCrest = new(
        name: "gettingStartedWithCrest",
        text: "Getting Started with Crest");
    public static readonly MenuLabel TranslatePage = new(name: "translatePage", text: "Translate Page");
    public static readonly MenuLabel OpenPageIn = new(name: "openPageIn", text: "Open Page in %@");

    // A page's context menu.
    public static readonly MenuLabel OpenLinkInPeek = new(name: "openLinkInPeek", text: "Open Link in Peek");
    public static readonly MenuLabel OpenLinkInSplitView = new(name: "openLinkInSplitView", text: "Open Link in Split View");
    public static readonly MenuLabel OpenLinkIn = new(name: "openLinkIn", text: "Open Link in");
    public static readonly MenuLabel OpenInCurrentSpace = new(name: "openInCurrentSpace", text: "Open in Current Space");
    public static readonly MenuLabel OpenInOtherSpace = new(name: "openInOtherSpace", text: "Open in Other Space");
    public static readonly MenuLabel OpenLinkInNewQuickWindow = new(
        name: "openLinkInNewQuickWindow",
        text: "Open Link in New Quick Window");
    public static readonly MenuLabel SearchWith = new(
        name: "searchWith",
        text: "Search with %@",
        textComment: "Searches for the selected text with the search engine the argument names.");
    public static readonly MenuLabel BlockElement = new(name: "blockElement", text: "Block Element");
    public static readonly MenuLabel Spelling = new(name: "spelling", text: "Spelling");
    public static readonly MenuLabel CheckSpellingWhileTyping = new(name: "checkSpellingWhileTyping",
        text: "Check Spelling While Typing");

    // The platform's standard menus as the Mac's menu bar holds them
    // (BrowserMacMenuBar), which a platform without a menu bar draws in its
    // application menu, naming its window's size as that platform does.
    public static readonly MenuLabel Edit = new(name: "edit", text: "Edit");
    public static readonly MenuLabel Undo = new(name: "undo", text: "Undo");
    public static readonly MenuLabel Redo = new(name: "redo", text: "Redo");
    public static readonly MenuLabel Cut = new(name: "cut", text: "Cut");
    public static readonly MenuLabel Copy = new(name: "copy", text: "Copy");
    public static readonly MenuLabel Paste = new(name: "paste", text: "Paste");
    public static readonly MenuLabel PasteAndMatchStyle = new(name: "pasteAndMatchStyle", text: "Paste and Match Style");
    public static readonly MenuLabel Delete = new(name: "delete", text: "Delete");
    public static readonly MenuLabel SelectAll = new(name: "selectAll", text: "Select All");
    public static readonly MenuLabel Find = new(name: "find", text: "Find");
    public static readonly MenuLabel FindEllipsis = new(name: "findEllipsis", text: "Find…");
    public static readonly MenuLabel EnterFullScreen = new(name: "enterFullScreen", text: "Enter Full Screen");
    public static readonly MenuLabel ExitFullScreen = new(name: "exitFullScreen", text: "Exit Full Screen");
    public static readonly MenuLabel Window = new(name: "window", text: "Window");
    public static readonly MenuLabel Minimize = new(name: "minimize", text: "Minimize");
    public static readonly MenuLabel Maximize = new(name: "maximize", text: "Maximize");
    public static readonly MenuLabel Restore = new(name: "restore", text: "Restore");
    public static readonly MenuLabel BringAllToFront = new(name: "bringAllToFront", text: "Bring All to Front");
    public static readonly MenuLabel QuitCrest = new(name: "quitCrest", text: "Quit Crest");

    public static readonly MenuLabel OnlyWebsite = new(name: "onlyWebsite", text: "Only %@");
    public static readonly MenuLabel ExcludeWebsite = new(name: "excludeWebsite", text: "Exclude %@");
    public static readonly MenuLabel RemoveHistoryEntry = new(name: "removeHistoryEntry", text: "Remove from History");
    public static readonly MenuLabel RemoveArchivedTab = new(name: "removeArchivedTab", text: "Remove from Archive");
    public static readonly MenuLabel RestoreSyncedTabs = new(name: "restoreSyncedTabs", text: "Restore All %lld Tabs from This Sync");

    public static readonly MenuLabel PinnedTabsIsFull = new(name: "pinnedTabsIsFull", text: "Pinned Tabs Is Full");

    // What a command that turns something on or off does now.
    public static readonly MenuLabel ShowReader = new(name: "showReader", text: "Show Reader");
    public static readonly MenuLabel HideReader = new(name: "hideReader", text: "Hide Reader");
    public static readonly MenuLabel ShowDeveloperToolbar = new(name: "showDeveloperToolbar", text: "Show Developer Toolbar");
    public static readonly MenuLabel HideDeveloperToolbar = new(name: "hideDeveloperToolbar", text: "Hide Developer Toolbar");
    public static readonly MenuLabel HideSidebar = new(name: "hideSidebar", text: "Hide Sidebar");
    public static readonly MenuLabel ShowSidebar = new(name: "showSidebar", text: "Show Sidebar");
    public static readonly MenuLabel DockSidebar = new(name: "dockSidebar", text: "Dock Sidebar");
    public static readonly MenuLabel TurnOffBlockingOn = new(name: "turnOffBlockingOn", text: "Turn Off Blocking on %@");
    public static readonly MenuLabel TurnOnBlockingOn = new(name: "turnOnBlockingOn", text: "Turn On Blocking on %@");

    // What a notice that offers Undo says went to the Archive.
    public static readonly MenuLabel TabsCleared = new(name: "tabsCleared", text: "Tabs Cleared");
    public static readonly MenuLabel TabArchived = new(name: "tabArchived", text: "Tab Archived");
    public static readonly MenuLabel TabsArchived = new(name: "tabsArchived", text: "%lld Tabs Archived");
    public static readonly MenuLabel GroupArchived = new(name: "groupArchived", text: "Group Archived");
    public static readonly MenuLabel FolderArchived = new(name: "folderArchived", text: "Folder Archived");

    // Picking by tapping: what starts it in a held row's menu, the header's
    // title while nothing is picked, and the bar's buttons (`SelectionBar`).
    public static readonly MenuLabel Select = new(name: "select", text: "Select");
    public static readonly MenuLabel SelectTabs = new(
        name: "selectTabs",
        text: "Select tabs",
        textComment: "The title over the tabs of a Space while the person selects some and none is selected yet.");
    public static readonly MenuLabel StartSelectingTabs = new(name: "startSelectingTabs", text: "Select Tabs");
    public static readonly MenuLabel Save = new(name: "save", text: "Save");
    public static readonly MenuLabel Group = new(
        name: "group",
        text: "Group",
        textComment: "A button whose menu puts the selected tabs in a new group or folder.");
    public static readonly MenuLabel Move = new(
        name: "move",
        text: "Move",
        textComment: "A button whose menu moves the selected tabs to another Space.");
    public static readonly MenuLabel Archive = new(name: "archive", text: "Archive");
    public static readonly MenuLabel More = new(name: "more", text: "More");

    // The developer toolbar's menus.
    public static readonly MenuLabel CaptureWindow = new(name: "captureWindow", text: "Capture Window");
    public static readonly MenuLabel ViewportWithSize = new(
        name: "viewportWithSize",
        text: "%@ — %@",
        textComment: "A viewport preview in a menu: its name, then its width and height in pixels.");

    public static IReadOnlyList<MenuLabel> All { get; } = [
        StopSharing, CopyLinkUrl, PinTab, PinTabs, TabsSelected, DeleteSpace,
        RenameTab, EditTab, ReplaceWithCurrentUrl, ReturnToSavedUrl, PullNewIcon, ClearIcon, ChangeIcon, UnpinTab, UnsaveTab,
        SaveTab, AddToGroup, NewGroup, AddToCurrentTabsFolder, NewFolder, RemoveFromFolder, RemoveFromGroup, SaveInFolder,
        SavedTabs, MoveToCurrentTabs, MoveToSpace, SplitWithCurrentTab, MoveLeft, MoveRight, RemoveFromSplit, KeepLoaded,
        StopKeepingLoaded, UnloadTab, CloseTab, DuplicateTab, DeleteTab, AddToSelection, SelectAllTabs,
        NewNestedFolder, RenameFolder, RenameGroup, FolderIcon, FolderColor, GroupColor, ConvertToGroup, ConvertToFolder,
        MoveToSavedTabs, MoveToSavedTabsAsFolder, MoveToFolder, TopLevel, CurrentTabs, FolderPath, ArchiveTabs, DeleteFolder,
        Ungroup, SelectAllItems,
        ItemsSelected, CopyLinkUrls, UnpinTabs, SaveTabs, UnsaveTabs, MoveToGroup, NewCurrentTabsFolder, NewSavedFolder,
        CombineInSplitView, SeparateSelectedSplits, KeepPagesLoaded, StopKeepingPagesLoaded, DuplicateTabs, UnloadPages,
        ArchiveSelectedTabs, DeleteTabs, DeselectAll,
        RenameSplitView, ChangeColor, SeparateAllTabs, CloseSplit,
        TidyOpenTabs, PasswordsOffInPrivateBrowsing, Passwords, PrivateBrowsing, LeavePrivateBrowsing, OpenInPrivateBrowsing, ClosePrivateTabs, Settings, EditSpace, NewSpace, NewSubSpace,
        Rename, EditCrest, MoveUp, MoveDown, SeparateFromSpace, MakeSubSpaceOf, LockSpace, DeleteSpaceAndSubSpaces,
        ResetAppearance, ArtworkCredits,
        ClearShortcut, ResetToDefault, WhenWebsiteUsesTheseKeys,
        Ask, Allow, Block, AskAgain, UseAppSettings,
        Remove, RemoveSpace,
        NoEarlierPages, NoLaterPages, ShowFullHistory,
        OpenSidePanel, ExtensionSettings, PinToToolbar, UnpinFromToolbar, DisableExtension, EnableExtension, ManageExtension,
        ManageExtensions, ViewOnChromeWebStore, RemoveExtension,
        AboutCrest, CheckForUpdates, SettingsEllipsis, StopAllAgents, GettingStartedWithCrest, TranslatePage, OpenPageIn,
        UnloadAllTabs,
        OpenLinkInPeek, OpenLinkInSplitView, OpenLinkIn, OpenLinkInNewQuickWindow, SearchWith, BlockElement,
        Edit, Undo, Redo, Cut, Copy, Paste, PasteAndMatchStyle, Delete, SelectAll, Find, FindEllipsis, EnterFullScreen,
        ExitFullScreen, Window, Minimize, Maximize, Restore, BringAllToFront, QuitCrest, Spelling, CheckSpellingWhileTyping,
        OnlyWebsite, ExcludeWebsite, RemoveHistoryEntry, RemoveArchivedTab, PinnedTabsIsFull, ChangeOneNumber, RepeatWhileHeld,
        TabsCleared, TabArchived, TabsArchived, GroupArchived, FolderArchived,
        Select, SelectTabs, Save, Group, Move, Archive, More,
        ShowReader, HideReader, ShowDeveloperToolbar, HideDeveloperToolbar, HideSidebar, ShowSidebar, DockSidebar, TurnOffBlockingOn, TurnOnBlockingOn,
        StartSelectingTabs, RestoreSyncedTabs, CaptureWindow, ViewportWithSize,
        EditUrl, CloseSidePanel,
        OpenInCurrentSpace, OpenInOtherSpace
    ];

    #endregion

    #region Variables

    /// The label's stable name.
    public string Name { get; }

    /// The English source text, plain or with `%lld` and `%@` placeholders.
    [Localized(AllowsFormat = true)]
    public string Text { get; }

    /// The optional note for translators.
    public string? TextComment { get; }

    #endregion

    #region Constructors

    private MenuLabel(string name, string text, string? textComment = null) {
        Name = name;
        Text = text;
        TextComment = textComment;
    }

    #endregion

    #region Actions - Lookup

    /// The label with `name`, or null when no label carries it.
    public static MenuLabel? Named(string? name) => All.FirstOrDefault(label => label.Name == name);

    #endregion

    #region Actions - Titles

    /// A plain menu title using this label.
    public MenuTitle Plain() {
        if (Placeholders(CountPlaceholder) + Placeholders(TextPlaceholder) > 0)
            throw new InvalidOperationException($"{Name}: a formatted menu label requires its argument.");
        return new MenuLabelTitle(this);
    }

    /// A counted menu title formatting this label with `count`.
    public MenuTitle WithCount(int count) {
        if (Placeholders(CountPlaceholder) != 1)
            throw new InvalidOperationException($"{Name}: this menu label does not take a count.");
        return new MenuCountTitle(this, count);
    }

    /// The title of a row that acts on `count` things: counted when the label
    /// counts them, plain when it does not.
    internal MenuTitle Counting(int count) => Placeholders(CountPlaceholder) == 1 ? new MenuCountTitle(this, count) : Plain();

    /// A named menu title formatting this label with `argument`.
    public MenuTitle WithName(string argument) {
        ArgumentNullException.ThrowIfNull(argument);
        RequireTextArguments(1);
        return new MenuNamedTitle(this, argument);
    }

    /// A menu title formatting this label with another localized title.
    public MenuTitle WithTitle(MenuTitle argument) {
        ArgumentNullException.ThrowIfNull(argument);
        RequireTextArguments(1);
        return new MenuComposedTitle(this, argument);
    }

    /// A menu title formatting this two-part label with localized `first`
    /// and literal `second`.
    public MenuTitle WithPair(MenuTitle first, string second) {
        ArgumentNullException.ThrowIfNull(first);
        ArgumentNullException.ThrowIfNull(second);
        RequireTextArguments(2);
        return new MenuPairTitle(this, first, second);
    }

    private int Placeholders(string placeholder) => Text.Split(placeholder).Length - 1;

    private void RequireTextArguments(int count) {
        if (Placeholders(TextPlaceholder) != count || Placeholders(CountPlaceholder) != 0)
            throw new InvalidOperationException($"{Name}: this menu label does not take {count} text arguments.");
    }

    #endregion
}
