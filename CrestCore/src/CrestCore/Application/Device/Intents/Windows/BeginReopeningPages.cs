using CrestCore.Application;

namespace CrestCore.Contracts;

/// The platform starts showing the pages of the windows this launch reopens.
/// The device store says so before the intent returns, until the pages settle,
/// `FinishReopeningPages` or a quit the person agreed to, so the next launch
/// knows when this one ended while they opened. Unless it `Reopens` them, as
/// when the person asked not to, the tabs that were loaded when Crest ended
/// stay unloaded. It publishes nothing.
public sealed record BeginReopeningPages(bool Reopens = true) : WindowIntent {
    #region Actions - Device

    /// Refused with `SaveFailed` when the device store cannot be written.
    internal override void Apply(Device device, CoreTurn turn) {
        try {
            turn.App.Pages.Reopening.Begin(Reopens, turn);
        } catch (StorageException error) {
            throw new Rejected(new SaveFailed(error.Reason));
        }
    }

    #endregion
}
