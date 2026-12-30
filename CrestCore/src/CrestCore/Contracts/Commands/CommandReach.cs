namespace CrestCore.Contracts;

/// Where a command still runs while no browser window has the keyboard, by
/// what does have it, which only the platform knows. A command that needs a
/// browser window has none.
internal sealed class CommandReach {
    #region Static Variables

    /// Whatever has the keyboard, or nothing, as opening a window does.
    internal static readonly CommandReach Anywhere = new(_ => true);

    /// Whatever has the keyboard, or nothing, on a platform that opens a window
    /// for it. A window that browses privately in place has to be there first.
    internal static readonly CommandReach PrivateWindow = new(_ => true, platform => !platform.BrowsesPrivatelyInPlace);

    /// Nothing has the keyboard, so the platform brings a browser window
    /// forward for the command.
    internal static readonly CommandReach BringsWindow = new(fronts => fronts.Count == 0);

    /// Any window of the application, as closing it does.
    internal static readonly CommandReach OwnWindow = new(fronts => fronts.Any(front => front.IsWindow));

    /// A Quick Window, with a page or without one yet.
    internal static readonly CommandReach QuickWindow = new(fronts => fronts.Contains(CommandFront.QuickWindow));

    #endregion

    #region Variables

    private readonly Func<IReadOnlyList<CommandFront>, bool> reaches;
    private readonly Func<DevicePlatform, bool> holds;

    #endregion

    #region Constructors

    private CommandReach(Func<IReadOnlyList<CommandFront>, bool> reaches, Func<DevicePlatform, bool>? holds = null) {
        this.reaches = reaches;
        this.holds = holds ?? (_ => true);
    }

    #endregion

    #region Actions - Reading

    /// Whether the command runs where `fronts` have the keyboard and no
    /// browser window does.
    internal bool Includes(IReadOnlyList<CommandFront> fronts) => reaches(fronts);

    /// Whether it also does on `platform`.
    internal bool Includes(IReadOnlyList<CommandFront> fronts, DevicePlatform platform) => holds(platform) && Includes(fronts);

    #endregion
}
