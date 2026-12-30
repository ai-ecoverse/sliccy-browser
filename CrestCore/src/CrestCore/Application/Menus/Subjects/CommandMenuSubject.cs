using CrestCore.Contracts;

namespace CrestCore.Application;

/// What a menu's command rows, and the menu bar's own, act on: a window and
/// the page it shows, as the commands read them, with the keys every command
/// this device offers answers to. A menu makes one for all of its rows.
internal sealed class CommandMenuSubject {
    #region Variables

    /// The window and page the rows act on, as the commands read them.
    internal CommandPlace Place { get; }

    /// The app the rows act in.
    internal CrestApp App => Place.App;

    /// The binding of every command the platform and its engines offer.
    private readonly Dictionary<BrowserCommand, ShortcutBinding> bindings;

    #endregion

    #region Constructors

    /// The rows at `place`. Reading them publishes nothing.
    internal CommandMenuSubject(CommandPlace place) {
        Place = place;
        var offered = Engines.OfferedCommands(App.RegisteredEngines(), App.Device);
        lock (App.Device.Gate) bindings = App.Device.Shortcuts(offered).Bindings.ToDictionary(binding => binding.Command);
    }

    #endregion

    #region Actions - Reading

    /// Whether the device offers `command`, by its platform and the engines
    /// registered.
    internal bool Offers(BrowserCommand command) => bindings.ContainsKey(command);

    #endregion

    #region Actions - Rows

    /// The row that runs `command`, titled as the command names itself in
    /// menus, with the keys it answers to on this device, enabled while the
    /// window could run it; or null where the device does not offer it.
    internal MenuRow? Row(BrowserCommand command) => Row(command, title: null);

    /// The row that runs `command`, enabled only while `isReady` holds too.
    internal MenuRow? Row(BrowserCommand command, bool isReady) {
        var row = Row(command);
        return row is MenuActionRow action ? action with { IsEnabled = isReady && action.IsEnabled } : row;
    }

    /// The row that runs `command` titled `title`, or as the command is called
    /// here now, as `Row` makes it.
    internal MenuRow? Row(BrowserCommand command, MenuTitle? title) {
        if (!bindings.TryGetValue(command, out var binding)) return null;
        var (choice, face) = (new MenuCommandChoice(command), command.FaceAt(Place));
        if (face is not null && command.ToggleAt(Place) is { } toggle)
            return new MenuToggleRow(face.Title, new SymbolMenuIcon(face.Symbol), choice, toggle.IsActive, Place.Allows(command), Keys(binding));
        return new MenuActionRow(title ?? face?.Title ?? new MenuCommandTitle(command), new SymbolMenuIcon(face?.Symbol ?? command.Symbol),
            choice, Place.Allows(command), IsDestructive: false, Keys(binding), command.IsOptionAlternate);
    }

    /// The keys a row shows: those of its command, which act on the Space the
    /// window shows, so a menu of another Space shows none.
    private KeyCombination? Keys(ShortcutBinding binding) =>
        Place.Context.SpaceId is { } spaceId && Place.Window is { } window && window.ShownSpaceId != spaceId ? null : binding.Keys;

    #endregion
}
