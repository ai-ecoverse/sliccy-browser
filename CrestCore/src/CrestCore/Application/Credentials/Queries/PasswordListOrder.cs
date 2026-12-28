using CrestCore.Application;

namespace CrestCore.Contracts;

/// Which of `Entries`, the passwords a list may show, a search for `Search`
/// finds with `Concern`, or with any or none where it is null, in the order
/// `Sort` puts them. It reads nothing the app holds, and the core keeps
/// neither the words nor the entries.
[HoldsSecrets]
[MessageLimit(MessageLimitAttribute.SessionBytes)]
public sealed record PasswordListOrder(IReadOnlyList<ListedPassword> Entries, string Search, PasswordSort Sort,
    PasswordConcern? Concern) : Query<PasswordListing> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override PasswordListing Answer(CrestApp app) => new(Order());

    /// The identities of the entries the list shows, in order.
    internal IReadOnlyList<Guid> Order() {
        ArgumentNullException.ThrowIfNull(Entries);
        ArgumentNullException.ThrowIfNull(Search);
        ArgumentNullException.ThrowIfNull(Sort);
        string words = Search.Trim();
        var shown = Entries.Where(entry => entry.Matches(words) && (Concern is null || entry.Concerns.Contains(Concern)));
        return [.. Sort.Order(shown).Select(entry => entry.Id)];
    }

    #endregion

    #region Actions - Text

    /// Names neither the words nor anything an entry holds.
    public override string ToString() => $"{nameof(PasswordListOrder)} {{ Entries = {Entries.Count}, Sort = {Sort.Name} }}";

    #endregion
}
