using System.Globalization;
using System.Text;

namespace CrestCore.Contracts;

/// A saved password as a list of them is searched and ordered, without the
/// password itself: the site it is saved for and the `Sites` added to it, its
/// username, the name the person gave it, its notes, what the list says of a
/// login that answers an HTTP authentication request, its `PasswordConcern`s,
/// and its dates in seconds since 1970. Notes may hold anything, so it is
/// kept and written about like a password.
[HoldsSecrets]
public sealed record ListedPassword(Guid Id, CredentialOrigin Origin, IReadOnlyList<CredentialOrigin> Sites, string Username,
    string? DisplayName, string? Notes, string? Authentication, IReadOnlyList<PasswordConcern> Concerns, double UpdatedAt,
    double? LastUsedAt, double? PasswordChangedAt) {
    #region Variables

    /// The name the list shows the login by: the one the person gave it, or
    /// its site's.
    internal string ShownName => DisplayName is { Length: > 0 } name ? name : Origin.Host;

    /// Everything about the login a search looks in.
    private IEnumerable<string?> SearchedText =>
        [Username, Origin.Spelling, .. Sites.Select(site => site.Spelling), DisplayName, Notes, Authentication];

    #endregion

    #region Actions - Searching

    /// Whether a search for `words` finds the login: any of its text holds
    /// them, whatever their case. No words find every login.
    internal bool Matches(string words) {
        string spelled = SpelledOut(words);
        return SearchedText.Any(text => text is not null && CultureInfo.CurrentCulture.CompareInfo.IndexOf(SpelledOut(text), spelled,
            CompareOptions.IgnoreCase) >= 0);
    }

    /// `text` with each sharp s as the double s it stands for, which the
    /// runtime's search keeps apart, then composed, since the search on iPhone
    /// and iPad fails where two texts compose the same letters differently.
    /// The runtime won't compose text holding U+FFFE, which stands for no
    /// character, so it becomes the replacement character first.
    private static string SpelledOut(string text) => text.Replace("ß", "ss", StringComparison.Ordinal)
        .Replace("ẞ", "SS", StringComparison.Ordinal).Replace('\uFFFE', '\uFFFD').Normalize(NormalizationForm.FormC);

    #endregion

    #region Actions - Text

    public override string ToString() => $"{nameof(ListedPassword)} {{ Id = {Id} }}";

    #endregion
}
