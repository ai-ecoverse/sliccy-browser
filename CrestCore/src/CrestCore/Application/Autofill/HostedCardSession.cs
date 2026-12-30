using CrestCore.Contracts;

namespace CrestCore.Application;

/// Payment cards are shared across regular Spaces. Only the native panel can see
/// a card after verification, and a card fills only after it too.
internal sealed class HostedCardSession(CrestApp app, LoginVault vault, Guid windowId, LoginManagement settings)
    : HostedAutofillSession<CardRecord>(app, vault, windowId, settings, VaultAutofillKind.Card, AutofillSectionKind.Card) {
    #region Variables

    protected override bool NeedsVerification => true;

    #endregion

    #region Actions - Settings

    internal LoginVaultStatus List(string search, out IReadOnlyList<SavedCard> cards, out IReadOnlyList<SavedAddress> addresses) {
        lock (App.Gate) {
            cards = [];
            addresses = [];
            if (!Settings.ShowsSettings()) return LoginVaultStatus.NoOffer;
            var status = Vault.ReadCards(out var records);
            if (status != LoginVaultStatus.Success) return status;
            status = Vault.ReadAddresses(out addresses);
            if (status != LoginVaultStatus.Success) return status;
            var words = search.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            cards = [.. records.Where(card => card.Matches(words)).OrderBy(card => card.Title, StringComparer.CurrentCultureIgnoreCase)
                .ThenBy(card => card.LastFour, StringComparer.Ordinal)];
            return LoginVaultStatus.Success;
        }
    }

    internal LoginVaultStatus Read(Guid id, long revision, out CardRecord? card) {
        lock (App.Gate) {
            card = null;
            return Settings.ShowsSettings() ? Vault.Read(VaultAutofillKind.Card, id, revision, out card) : LoginVaultStatus.NoOffer;
        }
    }

    #endregion

    #region Actions - Filling

    protected override IReadOnlyList<FillChoice> Choices(IReadOnlyList<FormField> fields, int focused) =>
        Vault.ReadCards(out var cards) != LoginVaultStatus.Success ? []
            : [.. cards.OrderBy(card => card.Network, StringComparer.CurrentCultureIgnoreCase)
                .ThenBy(card => card.LastFour, StringComparer.Ordinal)
                .Select(card => new FillChoice(new(Guid.NewGuid(), card.Network, $"{card.Masked} · {card.Expiry}"), card.Id, card.Revision))];

    protected override IReadOnlyList<AutofillValue> Plan(IReadOnlyList<FormField> fields, int focused, CardRecord card) =>
        new CardFill(fields, focused, card).AnswerWithoutApp(Now).Values;

    #endregion

    #region Actions - Saving a submitted form

    protected override CardRecord? Captured(LoginPageReport report, CredentialFormFacts facts) =>
        report.CaptureCard(facts, Now) is { } card ? card with { Id = Guid.NewGuid() } : null;

    protected override string? SaveDetail(CardRecord card) => SavedCard.Describe(card, 0).Detail;

    #endregion

    #region Actions - Scope

    /// A card also needs its tab to be the one its Space shows in the window.
    protected override LoginPageScope? Scope(LoginPageContext page, CredentialUse use) =>
        base.Scope(page, use) is { } scope && App.Device.OpenWindow(page.WindowId)?.Tab(scope.SpaceId) == scope.TabId ? scope : null;

    #endregion
}
