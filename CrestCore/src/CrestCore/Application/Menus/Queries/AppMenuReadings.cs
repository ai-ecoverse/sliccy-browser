using CrestCore.Application;

namespace CrestCore.Contracts;

/// What the application's own menu bar rows do now where `Context` says: each
/// `AppMenuAction` the device offers, and whether it can be chosen. A platform
/// with a menu bar of its own places them there, as `AppMenu` places them in
/// one menu elsewhere, and runs the one a person picks as an `AppMenuChoice`.
/// Whether the device can check for updates now (`CanCheckForUpdates`) is the
/// platform's to say.
public sealed record AppMenuReadings(CommandContext Context, bool CanCheckForUpdates = true) : Query<IReadOnlyList<AppMenuReading>> {
    #region Actions - Answering

    internal override IReadOnlyList<AppMenuReading> Answer(CrestApp app) {
        var subject = new CommandMenuSubject(new(app, Context));
        return [.. AppMenuAction.All.Select(action =>
            action.Reading(subject, isReady: action != AppMenuAction.CheckForUpdates || CanCheckForUpdates)).OfType<AppMenuReading>()];
    }

    #endregion
}
