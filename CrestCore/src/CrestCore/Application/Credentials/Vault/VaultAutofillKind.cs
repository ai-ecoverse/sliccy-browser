using System.Text.Json.Serialization.Metadata;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// What the vault keeps for forms, shared by every Space of the profile: an
/// address or a payment card. The two differ only in what each kind says here.
internal static class VaultAutofillKind {
    #region Static Variables

    internal static readonly VaultAutofillKind<AddressRecord> Address = new(
        recordKind: LoginVaultRecordKind.Address,
        json: AddressVaultJson.Default.AddressRecord,
        id: address => address.Id,
        prepared: address => (address with { StreetLines = address.Lines, Country = address.Country.ToUpperInvariant() }).Validated(),
        opened: address => address.Validated(),
        isSame: AddressPresentation.SameLocation,
        newAddress: (_, _) => null);

    internal static readonly VaultAutofillKind<CardRecord> Card = new(
        recordKind: LoginVaultRecordKind.Card,
        json: CardVaultJson.Default.CardRecord,
        id: card => card.Id,
        prepared: card => CardNumber.Read(card.Number) is { IsValid: true } number
            ? (card with { Number = number.Digits, SecurityCode = null }).Validated()
            : throw new Rejected(new InvalidAutofillRecord()),
        opened: card => card.SecurityCode is null ? card.Validated() : null,
        isSame: (saved, proposed) => saved.Number == proposed.Number,
        newAddress: (card, previous) => card.BillingAddressId != previous?.BillingAddressId ? card.BillingAddressId : null);

    #endregion
}

internal sealed class VaultAutofillKind<TRecord>(LoginVaultRecordKind recordKind, JsonTypeInfo<TRecord> json, Func<TRecord, Guid> id,
    Func<TRecord, TRecord> prepared, Func<TRecord, TRecord?> opened, Func<TRecord, TRecord, bool> isSame,
    Func<TRecord, TRecord?, Guid?> newAddress) where TRecord : class {
    #region Variables

    internal LoginVaultRecordKind RecordKind => recordKind;
    internal JsonTypeInfo<TRecord> Json => json;

    #endregion

    #region Actions - Reading

    internal Guid Id(TRecord record) => id(record);

    /// `record` as the vault stores it. Rejected when it breaks its limits.
    internal TRecord Prepared(TRecord record) => prepared(record);

    /// `record` as an opened row holds it, or null for one the vault never
    /// stores. Rejected when it breaks its limits.
    internal TRecord? Opened(TRecord record) => opened(record);

    /// Whether keeping `proposed` would keep what `saved` already does.
    internal bool IsSame(TRecord saved, TRecord proposed) => isSame(saved, proposed);

    /// The saved address `record` names that `previous` did not, which must
    /// still be there when the record is saved.
    internal Guid? NewAddress(TRecord record, TRecord? previous) => newAddress(record, previous);

    #endregion
}
