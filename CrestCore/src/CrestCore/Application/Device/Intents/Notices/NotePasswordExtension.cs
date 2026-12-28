using CrestCore.Application;

namespace CrestCore.Contracts;

/// An extension controls password saving in a page's profile, so Crest leaves
/// passwords and codes to it there. The first time on this device, whichever
/// Space the page is of, it publishes the `NoticeDue` that says so. It names
/// no page, so one of a private window leaves nothing about itself behind.
public sealed record NotePasswordExtension : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) => turn.App.Device.SayOnce(ToastNotice.PasswordsLeftToExtension, turn.Changes);

    #endregion
}
