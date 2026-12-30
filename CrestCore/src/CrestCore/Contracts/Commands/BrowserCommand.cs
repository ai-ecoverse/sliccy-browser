using System.Globalization;

using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// The presentation and live availability of a command that toggles page state.
internal sealed record CommandPageToggle(MenuLabel Label, string Symbol, bool IsActive, bool CanRun) {
    #region Variables

    /// What it does now, in English, for the search the core ranks.
    internal string ActionTitle => Label.Text;

    #endregion
}

#endregion

/// A browser command a person can reach from the menu bar, the launcher and
/// the shortcut settings list, and bind a key combination to.
///
/// A command carries everything that differs by command: its stored `Name`,
/// its section, its English title, search terms and symbol, its default keys
/// on each platform, which platform capability offers it, the engine
/// capability its whole feature needs, when a window and page can run it, what
/// performing it does, who answers its keys while a focused page uses them
/// too, whether an agent may run it, how it stands in a window's chrome as a
/// button, and, for a numbered command, what it selects. Persisted shortcut overrides are keyed by `Name`,
/// and stored layouts name their buttons by it, so a name never changes.
/// Making a command registers it. `All` holds them by section, in the order
/// the section's file declares them, which is the order the settings list
/// shows, so a section keeps to one file and an index in `All` means something
/// only within one build. Each command that `OffersInShortcuts` sits in one
/// group of one `ShortcutMenu`, which is where the menu bar shows it.
public sealed partial class BrowserCommand {
    #region Types

    /// Each platform performs a command with its own code until it adopts
    /// `PerformCommand`, so platform code can still dispatch on the kind.
    /// Every numbered command selects what the core's numbered-selection rule
    /// says, so they share one kind. The order of the kinds decides between two
    /// commands, as `InPrecedence` says.
    public enum Kinds {
        NewWindow,
        NewBlankWindow,
        NewTab,
        NewQuickWindow,
        NewPrivateWindow,
        CloseTabOrWindow,
        CloseWindow,
        OpenLocation,
        Back,
        Forward,
        ReloadPage,
        StopLoading,
        ReloadFromOrigin,
        ToggleSelectedTabPinned,
        DuplicateTab,
        ReopenClosedTab,
        ClearOtherTabs,
        ArchiveTab,
        PreviousTab,
        NextTab,
        MostRecentTab,
        SelectNumbered,
        PreviousSpace,
        NextSpace,
        ToggleReaderMode,
        ToggleContentBlocking,
        BlockElement,
        ShowBlockedElements,
        FindInPage,
        ZoomIn,
        ZoomOut,
        ActualSize,
        CopyPageLink,
        CopyPageLinkAsMarkdown,
        SharePage,
        ExportPDF,
        SaveWebArchive,
        PrintPage,
        ToggleSidebar,
        ShowHistory,
        ShowArchive,
        ShowDownloads,
        ShowWebInspector,
        SplitWithNextTab,
        FocusNextSplitCard,
        FocusPreviousSplitCard,
        RemoveTabFromSplit,
        SeparateSplitTabs,
        MoveSplitCardLeft,
        MoveSplitCardRight,
        ToggleDeveloperToolbar,
        ToggleTranslationToolbar,
        OpenFile,
        FindNext,
        FindPrevious,
        CapturePage,
        MostRecentTabBackward,
        ClearSiteCookies,
        ClearSiteCache,
        ToggleSelectedTabSaved,
        OpenNextExtension,
        ClearAllTabs,
        CollapseAllFolders,
        CopyPageTitle,
        ShowPageQRCode,
        OpenPageInPrivateWindow,
        ReturnToSavedAddress,
        ShowSpaces,
        CustomizeLayout,
        TogglePageOnly,
        ReloadOrStop,
        ShowSiteControls,
        ToggleLibrary,
        ListExtensions,
        OpenSettings
    }

    #endregion

    #region Static Variables

    /// Every command, by section and then as its section's file declares them.
    public static IReadOnlyList<BrowserCommand> All { get; }

    /// Every command in the order that decides between two of them: the first
    /// of those holding the same keys runs, and the palette offers the first of
    /// those matching a search equally above the rest. It is the order of the
    /// kinds, with the numbered Spaces after Next Space.
    internal static IReadOnlyList<BrowserCommand> InPrecedence { get; }

    #endregion

    #region Variables

    public Kinds Kind { get; }

    /// The spelling the device store keys the person's choice for the command by.
    public string Name { get; }

    /// Other names it was stored under, such as Site Controls' `pinTab` or a
    /// layout's `sidebarButton`.
    internal IReadOnlyList<string> FormerNames { get; }

    public CommandSection Section { get; }

    /// What the settings list, the launcher and the menu bar call the command.
    /// A numbered command's title carries its number.
    [Localized(Argument = nameof(Number))]
    public string Title { get; }

    /// The title with the number it carries, for text the core writes itself.
    internal string NumberedTitle => Number is { } number
        ? Title.Replace("%lld", Digit(number), StringComparison.Ordinal) : Title;

    /// What its button's tile and settings call the command where the title
    /// says more than a tile needs, or null where they call it by its title.
    [Localized]
    public string? ShortTitle { get; }

    /// What the command does, in a sentence, where its title leaves something
    /// unsaid.
    [Localized]
    public string? Summary { get; }

    /// What else the command is about beside its section, in the tags' order.
    public IReadOnlyList<CommandTag> Tags { get; }

    /// More words a search for the command should match, beyond its title and
    /// tags.
    [Localized]
    public string? SearchTerms { get; }

    /// The menu bar's label when it differs from the title, such as one that
    /// ends in an ellipsis because the command asks for more.
    [Localized]
    public string? MenuTitle { get; }

    /// The SF Symbol shown beside the command.
    public string Symbol { get; }

    /// The engine capability the command's whole feature depends on. An engine
    /// without it never offers the command. Document actions an active page may
    /// lack, such as printing, stay offered and are dimmed by the page instead.
    public EngineCapability? RequiredCapability { get; }

    /// What a numbered command selects from, and the position it selects,
    /// counting from one. Both are null for every other command.
    public NumberedSelectionTarget? Selects { get; }

    public int? Number { get; }

    /// The default keys on each platform that has one. A default never takes
    /// keys a person gave another command.
    public IReadOnlyList<ShortcutDefault> DefaultShortcuts { get; }

    /// The other chords the command answers to while it holds its default keys,
    /// such as the keypad's for zooming. They give way to a person's choice.
    public IReadOnlyList<ShortcutDefault> AlternateShortcuts { get; }

    /// Whether the command names a side of the screen rather than what comes
    /// before or after, so its arrow points to that side whichever way the
    /// interface reads.
    internal bool NamesSide { get; }

    /// The two commands this one is a button for: the one it runs on a page at
    /// rest, then the one it runs on a page still loading. It has no keys of
    /// its own, so it shows theirs. Empty for every other command.
    public IReadOnlyList<BrowserCommand> StandsFor { get; }

    /// Whether holding the command's keys runs it again and again until a
    /// person chooses otherwise: for stepping through something, such as tabs
    /// or zoom. Everything else runs once however long its keys are held.
    public bool RepeatsWhileHeld { get; }

    /// Where the command stands among the actions the palette offers before
    /// anything is typed, counting from one, or null when it waits to be typed.
    public int? PaletteRest { get; }

    /// The palette offers the command, in the order of the kinds, wherever
    /// the platform performs it. The commands that open the palette itself
    /// leave it out, and so do the numbered ones: they are chords rather than
    /// something anyone searches for by name, and the palette lists the tabs
    /// themselves.
    public bool OffersInPalette { get; }

    /// Whether the shortcut settings list the command, so a person can give it
    /// keys. What only a button of the layout runs leaves it out, and out of
    /// the menu bar and the palette with it.
    internal bool OffersInShortcuts { get; }

    /// Whether a menu that folds alternates shows the command in place of the
    /// one before it in its group while Option is held. Its keys are that
    /// command's with Option added, unless a person chose others.
    public bool IsOptionAlternate { get; }

    /// How the command stands in a window's chrome as a button, or null for
    /// one that never does: a numbered one, and the two halves of Reload or
    /// Stop, which stands for both.
    public CommandButton? Button { get; }

    /// Whether the command always runs before a page with focus sees its keys,
    /// whatever a person prefers. Opening, closing and switching tabs and
    /// windows stay the browser's, as in other browsers, so no page can keep a
    /// person in it.
    public bool IsReservedFromPages { get; }

    /// Who answers the command's keys while a focused page uses them too,
    /// until a person chooses otherwise: Crest for switching Spaces, Crest on
    /// a second press for Crest's own surfaces and pinning, and otherwise the
    /// page, as in other browsers, so a document editor that handles them runs
    /// its own Find or Save, and keys an editor presses again and again, such
    /// as indenting or zooming, stay the page's.
    public ShortcutPreference DefaultPreference { get; }

    /// Whether the command acts on a page, which a Quick Window or Peek in
    /// front shows too, so it runs on that page.
    public bool ActsOnPage { get; }

    /// Whether the command opens or puts away the command palette itself;
    /// every other command puts an open palette away before it runs.
    public bool ManagesPalette { get; }

    /// Whether the command closes what stands in front of the tab before the
    /// tab itself, so a window knows all that does before it runs.
    public bool ClosesFront { get; }

    /// Whether the palette lists the command only while it can run, for
    /// commands that mean nothing until something else happens first.
    public bool WaitsInPaletteUntilAvailable { get; }

    /// Which way the command steps through recent tabs when a held key opens
    /// the switcher, or null for any other command.
    public AdjacentDirection? RecentTabDirection { get; }

    /// Which way the command steps through Spaces, or null for other commands.
    public AdjacentDirection? SpaceDirection { get; }

    /// What of the window the command turns on or off, or null for one that
    /// turns nothing only the platform knows of.
    internal CommandSwitch? Turns { get; }

    /// Where the command runs while no browser window has the keyboard, or
    /// null for one that needs a browser window.
    internal CommandReach? WithoutWindow { get; }

    /// Whether an agent the person approved may run the command.
    internal AgentAccess Agents { get; }

    /// Whether only a device that shows several windows offers the command,
    /// which an iPhone, unlike an iPad, does not.
    private readonly bool needsSeveralWindows;

    /// The platforms whose capabilities support the command.
    public IReadOnlyList<DevicePlatform> Platforms { get; }

    /// Whether a platform offers the command, asked of its capabilities.
    private readonly Func<DevicePlatform, bool> supportedOn;

    /// What the command needs before it would do anything, in the order a
    /// person would be told what is missing.
    private readonly IReadOnlyList<CommandNeed> needs;

    /// What the command is called and drawn with where it is asked, when that
    /// follows what the window shows, or null for its own.
    private readonly Func<CommandPlace, CommandFace?>? faced;

    private readonly Func<DevicePlatform, CommandPageFacts?, Page?, CommandPageToggle?>? pageToggle;

    /// Performs the command in one turn.
    private readonly Action<CommandTurn> perform;

    #endregion

    #region Constructors

    /// Runs after every partial file's static fields, which registered every
    /// command.
    static BrowserCommand() {
        All = CommandRegistry.Sealed();
        InPrecedence = [.. All.OrderBy(command => command.Selects == NumberedSelectionTarget.Space ? Kinds.NextSpace : command.Kind)];
    }

    private BrowserCommand(Kinds kind, string name, CommandSection section, string title, string symbol,
        AgentAccess agents, Action<CommandTurn> perform,
        IReadOnlyList<ShortcutDefault>? shortcuts = null, string? searchTerms = null, string? menuTitle = null,
        EngineCapability? requiredCapability = null, NumberedSelectionTarget? selects = null, int? number = null,
        int? paletteRest = null, bool offersInPalette = true, bool offersInShortcuts = true,
        Func<DevicePlatform, bool>? supportedOn = null,
        IReadOnlyList<CommandNeed>? needs = null, Func<CommandPlace, CommandFace?>? faced = null,
        bool reservedFromPages = false, ShortcutPreference? whenPageUsesKeys = null, bool optionAlternate = false,
        bool actsOnPage = false, bool managesPalette = false, bool closesFront = false, bool waitsInPaletteUntilAvailable = false,
        AdjacentDirection? recentTabDirection = null, CommandReach? withoutWindow = null,
        Func<DevicePlatform, CommandPageFacts?, Page?, CommandPageToggle?>? pageToggle = null,
        AdjacentDirection? spaceDirection = null, IReadOnlyList<string>? formerNames = null, string? shortTitle = null,
        string? summary = null, CommandButton? button = null, bool standsInLayout = true, bool repeatsWhileHeld = false,
        IReadOnlyList<ShortcutDefault>? alternates = null, IReadOnlyList<BrowserCommand>? standsFor = null,
        IReadOnlyList<CommandTag>? tags = null, bool namesSide = false, CommandSwitch? turns = null,
        bool needsSeveralWindows = false) {
        Kind = kind;
        Name = name;
        FormerNames = formerNames ?? [];
        Section = section;
        Title = title;
        ShortTitle = shortTitle;
        Summary = summary;
        SearchTerms = searchTerms;
        MenuTitle = menuTitle;
        Symbol = symbol;
        RequiredCapability = requiredCapability;
        Selects = selects;
        Number = number;
        DefaultShortcuts = shortcuts ?? [];
        AlternateShortcuts = alternates ?? [];
        NamesSide = namesSide;
        Turns = turns;
        StandsFor = standsFor ?? [];
        RepeatsWhileHeld = repeatsWhileHeld;
        PaletteRest = paletteRest;
        OffersInPalette = offersInPalette;
        OffersInShortcuts = offersInShortcuts;
        IsOptionAlternate = optionAlternate;
        Button = standsInLayout ? button ?? CommandButton.Plain : null;
        IsReservedFromPages = reservedFromPages;
        DefaultPreference = reservedFromPages ? ShortcutPreference.PreferCrest : whenPageUsesKeys ?? ShortcutPreference.PreferWebsite;
        ActsOnPage = actsOnPage;
        ManagesPalette = managesPalette;
        ClosesFront = closesFront;
        WaitsInPaletteUntilAvailable = waitsInPaletteUntilAvailable;
        RecentTabDirection = recentTabDirection;
        SpaceDirection = spaceDirection;
        WithoutWindow = withoutWindow;
        this.needsSeveralWindows = needsSeveralWindows;
        this.supportedOn = supportedOn ?? (_ => true);
        Platforms = [.. DevicePlatform.All.Where(SupportsPlatform)];
        this.needs = needs ?? [];
        this.faced = faced;
        this.pageToggle = pageToggle;
        this.perform = perform;
        Agents = agents;
        Tags = CommandTag.Of(this, tags ?? []);
        CommandRegistry.Add(this);
    }

    #endregion

    #region Actions - Lookup

    /// The command stored as `name`, now or in an earlier release.
    public static BrowserCommand? Named(string? name) => name is null ? null : All.FirstOrDefault(command => command.IsNamed(name));

    private bool IsNamed(string name) => Name == name || FormerNames.Contains(name);

    /// The command's default on `platform`, as the catalog writes it, or null
    /// when it has none there.
    public ShortcutDefault? DefaultShortcut(DevicePlatform platform) =>
        DefaultShortcuts.FirstOrDefault(shortcut => shortcut.Platform == platform);

    /// The digit a numbered command is held under, with `modifiers`.
    internal KeyCombination NumberKeys(ShortcutModifiers modifiers) => Character(Digit(Number ?? 0), modifiers);

    /// Whether `platform` supports the command, by its capabilities.
    public bool SupportsPlatform(DevicePlatform platform) {
        ArgumentNullException.ThrowIfNull(platform);
        return supportedOn(platform);
    }

    /// Whether an engine that supports what `supports` names offers the
    /// command: it needs no capability, or its capability is supported.
    public bool IsOffered(Func<EngineCapability, bool> supports) => RequiredCapability is not { } required || supports(required);

    /// Whether `platform` and an engine supporting `supports` offer the command.
    public bool IsOffered(DevicePlatform platform, Func<EngineCapability, bool> supports) {
        ArgumentNullException.ThrowIfNull(platform);
        return supportedOn(platform) && IsOffered(supports);
    }

    /// Whether `device` and an engine supporting `supports` offer the command.
    internal bool IsOffered(Device device, Func<EngineCapability, bool> supports) =>
        (device.OpensSeveralWindows || !needsSeveralWindows) && IsOffered(device.Platform, supports);

    /// Whether an agent may ask for the command in `app`: it says so itself,
    /// and the device and its engines offer it.
    internal bool IsOfferedToAgents(CrestApp app) =>
        Agents.IsOffered && IsOffered(app.Device, app.RegisteredEngines().Offered.Contains);

    /// Where a numbered command leads among `choices`, or null when there is
    /// nothing at its number or it selects nothing.
    public NumberedSelection? Selecting(NumberedChoices choices) =>
        Selects is { } target && Number is { } number && target.Choose(choices, number - 1) is { } choice
            ? new(this, target, choice.SpaceId, choice.TabId) : null;

    #endregion

    #region Actions - Availability

    /// Whether a window whose facts are `facts` can run the command now, as far
    /// as the window knows: what the page in front says is asked at a place.
    public bool IsAvailable(WindowCommandFacts facts) {
        ArgumentNullException.ThrowIfNull(facts);
        return Missing(new(facts)) is null;
    }

    /// The first thing the command needs that `conditions` don't meet, or null
    /// while it can run.
    internal CommandNeed? Missing(CommandConditions conditions) => needs.FirstOrDefault(need => !need.IsMet(conditions));

    /// What the command is called and drawn with at `place` now, or null for
    /// its own title and symbol.
    internal CommandFace? FaceAt(CommandPlace place) =>
        ToggleAt(place) is { } toggle ? new(new MenuLabelTitle(toggle.Label), toggle.Symbol, toggle.IsActive)
            : faced?.Invoke(place);

    /// The command's live toggle presentation at `place`, when the platform uses it.
    internal CommandPageToggle? ToggleAt(CommandPlace place) =>
        PageToggle(place.App.Device.Platform, place.Context.PageFacts, place.ShownPage?.Page);

    /// Whether the command turns something about the shown page on or off.
    internal bool HasPageToggle => pageToggle is not null;

    /// The command's live toggle presentation, when the platform uses it.
    internal CommandPageToggle? PageToggle(DevicePlatform platform, CommandPageFacts? facts, Page? page) =>
        pageToggle?.Invoke(platform, facts, page);

    /// Runs the command in `turn`.
    internal void Perform(CommandTurn turn) => perform(turn);

    #endregion

    #region Actions - Catalog

    /// The Mac and iPad, which share one set of keys.
    private static IReadOnlyList<DevicePlatform> ApplePlatforms => [DevicePlatform.Desktop, DevicePlatform.Mobile];

    /// The same keys on every platform. Command is each platform's shortcut
    /// key, so most commands read the same on Windows.
    private static IReadOnlyList<ShortcutDefault> Everywhere(KeyCombination keys) =>
        [.. DevicePlatform.All.Select(platform => new ShortcutDefault(platform, keys))];

    /// `keys` on the Mac and iPad, and on Windows `windows`: the keys its
    /// browsers use for the command, or none where the Apple keys would be the
    /// system's there or would type a character on some keyboards.
    private static IReadOnlyList<ShortcutDefault> ElseOnWindows(KeyCombination keys, KeyCombination? windows) => [
        .. ApplePlatforms.Select(platform => new ShortcutDefault(platform, keys)),
        .. windows is null ? [] : new[] { new ShortcutDefault(DevicePlatform.Windows, windows) }
    ];

    private static KeyCombination Character(string character, ShortcutModifiers modifiers) => new(character, false, modifiers);

    private static KeyCombination Special(ShortcutSpecialKey key, ShortcutModifiers modifiers) => new(key.Name, true, modifiers);

    private static string Digit(int number) => number.ToString(CultureInfo.InvariantCulture);

    #endregion
}
