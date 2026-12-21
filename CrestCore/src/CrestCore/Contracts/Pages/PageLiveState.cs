namespace CrestCore.Contracts;

/// The live state of a page that rules and views read: what its engine last
/// showed (see `PageSnapshot`), and why its latest navigation failed. A
/// failure stays until another navigation commits a new document, or the
/// page is asked to load again or to leave the failure, so an engine that
/// retries on its own keeps showing it. A failure over the document the page
/// still shows lets the page go back to that document. Never saved or synced.
public sealed record PageLiveState(string? Url, string? PendingUrl, string Title, bool IsLoading, bool CanGoBack,
    bool CanGoForward, PageSecurity Security, PageFailure? Failure, PageMediaActivity Media) {
    #region Static Variables

    /// A page its engine has shown nothing in yet.
    public static PageLiveState Blank { get; } = new(Url: null, PendingUrl: null, Title: "", IsLoading: false, CanGoBack: false,
        CanGoForward: false, PageSecurity.None, Failure: null, PageMediaActivity.None);

    #endregion

    #region Variables

    /// The address the page shows the person: the one that failed, the one
    /// the person or Crest asked for while the page heads there, or its
    /// document's own. A navigation the page started itself shows its address
    /// once it commits, because until then its own document stays on screen.
    /// A page another one opened shows the address it was opened for.
    [Resolved]
    public string? Address => Failure?.Url ?? RequestedUrl ?? Url;

    /// What an address field shows for `Address`, as `WebAddress.Display`
    /// reads it, or null while the page shows none.
    [Resolved]
    public AddressLines? DisplayAddress => DisplayedAddress.Lines(Address);

    /// The address the page was asked for or opened for, while it heads there
    /// and shows no document of it yet, or null.
    internal string? RequestedUrl { get; init; }

    /// Remembers what `DisplayAddress` read, so a page that publishes again
    /// with the same address reads it without parsing. The page that owns
    /// the state hands each state it makes the same one; it is never part of
    /// the state's value.
    internal DisplayedAddress DisplayedAddress { private get; init; } = new();

    #endregion
}
