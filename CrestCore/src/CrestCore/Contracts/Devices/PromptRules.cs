namespace CrestCore.Contracts;

/// How a platform owns page prompts and handles site permission requests.
internal sealed class PromptRules {
    #region Variables

    /// Whether a page's question that can no longer be answered where it was
    /// asked is refused: once its page moves to another window or Space, or its
    /// window closes while the page lives on, the engine still waiting hears
    /// the refusal, and once its engine's binding retires, it settles. True on
    /// Windows, whose questions belong to the window and Space that show them
    /// (`WindowPromptQueue`). False on the Mac, iPhone and iPad, where a
    /// question follows its page and only the core's `PromptSettled` closes it.
    internal bool RefusesStrandedPagePrompts { get; }

    /// Whether a question is answered only from the window that shows it, and
    /// an extension installs only through a review a window shows: an answer or
    /// a cancel that reaches the core bare, rather than inside
    /// `AnswerWindowPrompt` or as `CancelExtensionReview`, is refused, and so
    /// is `InstallExtension`, whose way in is `BeginExtensionReview`. True on
    /// Windows, whose interface answers what its window's `WindowPromptQueue`
    /// lists. False on the Mac, iPhone and iPad, which send the bare answers
    /// and installs.
    internal bool AnswersOnlyThroughWindows { get; }

    /// Describes the denial that closes a waiting permission and marks Allow as
    /// prominent. True on Windows, which reads the core's prompt queue. False
    /// on the Apple platforms, whose own presenters handle this.
    internal bool DescribesPermissionDismissal { get; }

    /// Whether the waiting permission shows the whole, cleaned origin within
    /// SiteOrigin's bounds. True on Windows, whose panel wraps the address.
    /// Apple presentations keep their own formatting.
    internal bool ShowsFullPermissionOrigins { get; }

    /// Keeps an unremembered denial one-time even if a persistent block was
    /// saved while the request waited. True on Windows, which uses a one-time
    /// denial to dismiss its request.
    internal bool HonorsOneTimeDenials { get; }

    /// Whether the host offers external-application navigation through the core's question.
    internal bool HandlesExternalApplications { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal PromptRules(
        bool refusesStrandedPagePrompts,
        bool answersOnlyThroughWindows,
        bool describesPermissionDismissal,
        bool showsFullPermissionOrigins,
        bool honorsOneTimeDenials,
        bool handlesExternalApplications) {
        RefusesStrandedPagePrompts = refusesStrandedPagePrompts;
        AnswersOnlyThroughWindows = answersOnlyThroughWindows;
        DescribesPermissionDismissal = describesPermissionDismissal;
        ShowsFullPermissionOrigins = showsFullPermissionOrigins;
        HonorsOneTimeDenials = honorsOneTimeDenials;
        HandlesExternalApplications = handlesExternalApplications;
    }

    #endregion
}
