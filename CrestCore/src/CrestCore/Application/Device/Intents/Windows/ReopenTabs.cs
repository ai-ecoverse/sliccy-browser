using CrestCore.Application;

namespace CrestCore.Contracts;

/// The window `WindowId` shows what it opened with, so the core loads again
/// behind it the tabs it hosted that were loaded when Crest ended, unless the
/// person turned that off. A platform that hosts its pages itself is asked for
/// each with `LoadHostTab`. A window that hosted none loads none.
public sealed record ReopenTabs(Guid WindowId) : WindowIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => turn.App.Pages.Reopening.Ready(WindowId);

    #endregion
}
