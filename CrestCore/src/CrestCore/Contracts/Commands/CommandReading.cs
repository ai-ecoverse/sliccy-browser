using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a key, a button, a menu's row or an agent asks a command turn to do.
public sealed record CommandCall(BrowserCommand Command);

/// What one call would do now, which everything that shows a command draws.
/// `IsOn` says whether what the command turns on or off is on, or null for
/// one that turns nothing. `Obstacle` is why it would do nothing, or null
/// while it can run, and `ObstacleLasts` when nothing a person does in the
/// window changes that, as when the page's engine can't do it. `Title` and
/// `Icon` are there only while the command's own are not right.
public sealed record CommandReading(CommandCall Call, bool? IsOn, Rejection? Obstacle, bool ObstacleLasts, MenuTitle? Title = null,
    MenuIcon? Icon = null);

/// Every command this device offers as it stands in the place `Context` names,
/// answered together, so one question serves everything a window draws. A
/// platform asks when what it says of the window or page changes and when a
/// change named here arrives, and draws the last answer until then.
[RefreshedBy(typeof(WindowChanged), typeof(WindowClosed), typeof(WorkspaceChanged), typeof(WorkspaceClosed), typeof(SpacesChanged),
    typeof(TabsChanged), typeof(FoldersChanged), typeof(ArchiveChanged), typeof(SpaceSettingsChanged), typeof(SpaceLockChanged),
    typeof(EnginesChanged), typeof(FilterListsChanged), typeof(SiteContentBlockingChanged), typeof(PagePreferencesChanged),
    typeof(SiteZoomChanged), typeof(PageOpened), typeof(PageChanged), typeof(PageRemoved), typeof(TransientPagePromoted))]
public sealed record CommandReadings(CommandContext Context) : Query<IReadOnlyList<CommandReading>> {
    #region Actions - Answering

    /// Reads each offered command against the place as it stands.
    internal override IReadOnlyList<CommandReading> Answer(CrestApp app) {
        var place = new CommandPlace(app, Context);
        return [.. BrowserCommand.All
            .Where(command => command.IsOffered(app.Device.Platform, app.RegisteredEngines().Offered.Contains))
            .Select(command => place.Reading(new CommandCall(command)))];
    }

    #endregion
}
