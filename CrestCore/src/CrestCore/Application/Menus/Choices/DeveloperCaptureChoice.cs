using CrestCore.Application;

namespace CrestCore.Contracts;

/// Acts on the same hosted page that offered a developer capture action.
public sealed record DeveloperCaptureChoice(DeveloperCaptureAction Action) : MenuChoice {
    #region Actions - Choosing

    internal override void Perform(CommandTurn turn) {
        if (DeveloperCaptureMenu.PageFor(turn.Place) is { } page) turn.Directly().Request(Action.RequestFor(page.Id));
    }

    #endregion
}
