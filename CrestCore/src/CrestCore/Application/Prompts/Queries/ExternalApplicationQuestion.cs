using CrestCore.Application;

namespace CrestCore.Contracts;

/// The question a page of `Origin` in the Space `SpaceName` names asks before
/// the system opens `Destination` in another app. `ExternalApplicationHandoff`
/// asks it of itself; a platform that decides the hand-off reads it here.
public sealed record ExternalApplicationQuestion(SiteOrigin Origin, string Destination, string SpaceName)
    : Query<ExternalApplicationPrompt> {
    #region Actions - Answering

    internal override ExternalApplicationPrompt Answer(CrestApp app) =>
        Describe(Origin, UrlScheme.SpelledIn(Destination) ?? "link", Destination, SpaceName);

    /// A host stands for a hierarchical address, and a destination without
    /// one shows its path without the query or fragment.
    internal static ExternalApplicationPrompt Describe(SiteOrigin origin, string scheme, string address, string spaceName) {
        var path = address[(address.IndexOf(':') + 1)..];
        var suffix = path.AsSpan().IndexOfAny('?', '#');
        if (suffix >= 0) path = path[..suffix];
        var destination = path.StartsWith("//", StringComparison.Ordinal) &&
            Uri.TryCreate(address, UriKind.Absolute, out var url) && url.Host.Length > 0
            ? $"{scheme}://{url.IdnHost}" : $"{scheme}:{path}";
        var space = new PromptLiteralText(spaceName);
        return new(
            PromptLabel.ExternalApplicationQuestion.Naming(PromptLiteral.Origin.Text(scheme)),
            PromptLabel.ExternalApplicationScope.Pairing(
                PromptLabel.ExternalApplicationDestination.Pairing(PromptLiteral.Host.Text(origin.Host), PromptLiteral.Host.Text(destination)),
                space),
            [
                new(PromptLabel.OpenExternalApplication.Plain(), ExternalApplicationChoice.Open, IsDefault: true, AnswersEscape: false),
                new(PromptLabel.RememberExternalApplication.Naming(space), ExternalApplicationChoice.AlwaysAllow, IsDefault: false,
                    AnswersEscape: false),
                new(PromptLabel.Cancel.Plain(), ExternalApplicationChoice.Cancel, IsDefault: false, AnswersEscape: true)
            ]);
    }

    #endregion
}
