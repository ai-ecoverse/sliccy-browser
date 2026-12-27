using CrestCore.Contracts;

namespace CrestCore.Application;

/// Saved addresses, shared across regular Spaces.
internal sealed class HostedAddressSession(CrestApp app, LoginVault vault, Guid windowId, LoginManagement settings)
    : HostedAutofillSession<AddressRecord>(app, vault, windowId, settings, VaultAutofillKind.Address, AutofillSectionKind.Address) {
    #region Variables

    protected override bool NeedsVerification => false;

    #endregion

    #region Actions - Settings

    internal LoginVaultStatus List(string search, out IReadOnlyList<SavedAddress> addresses) {
        lock (App.Gate) {
            addresses = [];
            if (!Settings.ShowsSettings()) return LoginVaultStatus.NoOffer;
            var status = Vault.ReadAddresses(out var found);
            if (status == LoginVaultStatus.Success) addresses = AddressPresentation.Search(found, search);
            return status;
        }
    }

    #endregion

    #region Actions - Filling

    /// A label typed into Settings can itself contain an address. Keep it in
    /// the native editor, along with all the other record fields.
    protected override IReadOnlyList<FillChoice> Choices(IReadOnlyList<FormField> fields, int focused) =>
        Vault.ReadAddresses(out var records) != LoginVaultStatus.Success ? []
            : [.. AddressPresentation.Search(records, "").Where(entry => Plan(fields, focused, entry.Record).Count > 0)
                .Select((entry, index) => new FillChoice(new(Guid.NewGuid(), $"Address {index + 1}", null), entry.Record.Id, entry.Revision))];

    protected override IReadOnlyList<AutofillValue> Plan(IReadOnlyList<FormField> fields, int focused, AddressRecord address) =>
        new AddressFill(fields, focused, address).AnswerWithoutApp(Now).Values;

    #endregion

    #region Actions - Saving a submitted form

    protected override AddressRecord? Captured(LoginPageReport report, CredentialFormFacts facts) =>
        report.CaptureAddress(facts, Now) is { } address ? address with { Id = Guid.NewGuid(), Label = "Address" } : null;

    protected override string? SaveDetail(AddressRecord address) => null;

    #endregion
}
