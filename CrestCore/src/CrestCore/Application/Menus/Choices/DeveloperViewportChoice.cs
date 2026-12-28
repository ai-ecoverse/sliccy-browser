using CrestCore.Application;

namespace CrestCore.Contracts;

/// Selects a preview on the page that offered the viewport menu.
public sealed record DeveloperViewportChoice(Guid PageId, DeveloperViewportPreset Preset) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (!turn.App.Device.Platform.SupportsDeveloperToolbar || turn.Place.Context.PageId != PageId) return;
        turn.Directly().Request(new SelectDeveloperViewport(PageId, Preset));
    }

    #endregion
}
