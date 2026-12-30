using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// The question the page asks before its engine sends a form again. Without
/// one nobody can answer for the page, so the engine sends nothing.
public sealed record FormResubmissionPlan(FormResubmissionPrompt? Prompt);

/// The host shows this question in the window that shows the page, its
/// buttons in the order the Mac lays them out.
public sealed record FormResubmissionPrompt(PromptText Title, PromptText Detail, IReadOnlyList<FormResubmissionButton> Buttons);

/// One button of the question: whether pressing it sends the form again,
/// whether Return presses it, and whether Escape does. One that sends is
/// drawn as destructive.
public sealed record FormResubmissionButton(PromptText Title, bool Sends, bool IsDefault, bool AnswersEscape);

#endregion

/// Asks before the page `PageId` shows the answer to a form again by sending
/// the form to `Address` once more, as reloading it does, or going back to it
/// once its engine kept no copy. The question starts on Cancel, which answers
/// Return and Escape alike, so no key sends a form by itself.
public sealed record FormResubmission(Guid PageId, string Address) : Query<FormResubmissionPlan> {
    #region Actions - Answering

    internal override FormResubmissionPlan Answer(CrestApp app) =>
        app.Prompts.Asking(PageId) is { } page && PromptContext.AccessibleSpace(app.Device, page.WorkspaceId, page.SpaceId) is not null
            ? new(Describe()) : new(Prompt: null);

    private FormResubmissionPrompt Describe() =>
        new(PromptLabel.SendFormAgainQuestion.Plain(), PromptLabel.SendFormAgainDetail.Naming(Server()), [
            new(PromptLabel.Cancel.Plain(), Sends: false, IsDefault: true, AnswersEscape: true),
            new(PromptLabel.SendFormAgain.Plain(), Sends: true, IsDefault: false, AnswersEscape: false)
        ]);

    /// The server the form goes to, with its port only when it is not the
    /// scheme's default.
    private PromptText Server() => Uri.TryCreate(Address, UriKind.Absolute, out var address)
        ? new AuthenticationSource(address.Host, address.Port, address.Scheme).Shown() : PromptLabel.Product.Plain();

    #endregion
}
