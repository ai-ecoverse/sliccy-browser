using CrestCore.Application;

namespace CrestCore.Contracts;

/// A row the menu bar offers beside Crest's commands: the application's own,
/// under the application's and the Help menus, and translating the whole
/// page, which no shortcut names. `All` is append-only, since a row travels as its index.
public sealed class AppMenuAction {
    #region Static Variables

    public static readonly AppMenuAction About = Requesting(name: "about", MenuLabel.AboutCrest, symbol: "info.circle",
        _ => new ShowAbout());

    /// Checks for updates; whether the device can now is the platform's to
    /// say, so the menu takes it from the question.
    public static readonly AppMenuAction CheckForUpdates = Requesting(name: "checkForUpdates", MenuLabel.CheckForUpdates,
        symbol: "arrow.triangle.2.circlepath", _ => new CheckForUpdates());

    public static readonly AppMenuAction Settings = Requesting(name: "settings", MenuLabel.SettingsEllipsis, symbol: "gearshape",
        _ => new OpenSettings(), keys: FixedShortcut.Settings.Keys(DevicePlatform.Windows));

    /// Ends every agent's connection and keeps agents out of the tabs they
    /// used until Crest quits, while any agent is connected, where agents may
    /// use Crest.
    public static readonly AppMenuAction StopAllAgents = new(name: "stopAllAgents", MenuLabel.StopAllAgents, symbol: "stop.circle",
        keys: null, offers: subject => subject.App.Device.Platform.OffersAgents,
        allows: subject => subject.App.Device.HasConnectedAgents,
        perform: (_, turn) => turn.Commit(new StopAllAgents()));

    public static readonly AppMenuAction GettingStarted = Requesting(name: "gettingStarted", MenuLabel.GettingStartedWithCrest,
        symbol: "graduationcap", _ => new OpenGettingStarted());

    /// Translates the whole page the window shows, offered while the
    /// translation toolbar is and enabled while it can show.
    public static readonly AppMenuAction TranslatePage = new(name: "translatePage", MenuLabel.TranslatePage, symbol: "translate",
        keys: null, offers: subject => subject.Offers(BrowserCommand.ToggleTranslationToolbar),
        allows: subject => subject.Place.ShownPage is not null
            && subject.Place.Allows(BrowserCommand.ToggleTranslationToolbar),
        perform: (subject, turn) => turn.Request(new TranslateHostPage(subject.Place.ShownPage!.Id)));

    public static IReadOnlyList<AppMenuAction> All { get; } =
        [About, CheckForUpdates, Settings, StopAllAgents, GettingStarted, TranslatePage];

    #endregion

    #region Variables

    /// The row's stable name.
    public string Name { get; }

    /// What the row is called.
    public MenuLabel Label { get; }

    /// The SF Symbol beside the row.
    public string Symbol { get; }

    /// The keys that run the row, or none.
    public KeyCombination? Keys { get; }

    /// Whether the menu bar holds the row.
    private readonly Func<CommandMenuSubject, bool> offers;

    /// Whether the row can run now.
    private readonly Func<CommandMenuSubject, bool> allows;

    /// What choosing the row does, in the turn it was chosen in.
    private readonly Action<CommandMenuSubject, CommandTurn> perform;

    #endregion

    #region Constructors

    private AppMenuAction(string name, MenuLabel label, string symbol, KeyCombination? keys, Func<CommandMenuSubject, bool> offers,
        Func<CommandMenuSubject, bool> allows, Action<CommandMenuSubject, CommandTurn> perform) {
        Name = name;
        Label = label;
        Symbol = symbol;
        Keys = keys;
        this.offers = offers;
        this.allows = allows;
        this.perform = perform;
    }

    #endregion

    #region Actions - Lookup

    public static AppMenuAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion

    #region Actions - Menus

    /// The row for `subject`, enabled only while `isReady` holds too, or null
    /// when the menu bar does not hold it.
    internal MenuRow? Row(CommandMenuSubject subject, bool isReady = true) => offers(subject)
        ? new MenuActionRow(Label.Plain(), new SymbolMenuIcon(Symbol), new AppMenuChoice(this), isReady && allows(subject),
            IsDestructive: false, Keys)
        : null;

    /// What the row does now for `subject`, choosable only while `isReady`
    /// holds too, or null when the menu bar does not hold it.
    internal AppMenuReading? Reading(CommandMenuSubject subject, bool isReady) =>
        offers(subject) ? new(this, isReady && allows(subject)) : null;

    /// Does what choosing the row asks, when the menu bar still holds it
    /// enabled. The shown page is read in the turn the row was chosen in.
    internal void Run(CommandMenuSubject subject, CommandTurn turn) {
        if (offers(subject) && allows(subject)) perform(subject, turn);
    }

    #endregion

    #region Actions - Catalog

    /// A row that asks the platform for the action `action` makes.
    private static AppMenuAction Requesting(string name, MenuLabel label, string symbol,
        Func<CommandMenuSubject, PlatformAction> action, KeyCombination? keys = null) =>
        new(name, label, symbol, keys, _ => true, _ => true, (subject, turn) => turn.Request(action(subject)));

    #endregion
}
