using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed record SavedAddress(AddressRecord Record, long Revision);

internal sealed partial class LoginVault {
    #region Actions - Addresses and cards

    // The empty owner reserves a profile-wide namespace that no Space may own.
    internal LoginVaultStatus ReadAddresses(out IReadOnlyList<SavedAddress> addresses) =>
        ReadAll(VaultAutofillKind.Address, (address, revision) => new SavedAddress(address, revision), out addresses);

    /// Only the masked description of each card leaves the vault.
    internal LoginVaultStatus ReadCards(out IReadOnlyList<SavedCard> cards) => ReadAll(VaultAutofillKind.Card, SavedCard.Describe, out cards);

    private LoginVaultStatus ReadAll<TRecord, TSaved>(VaultAutofillKind<TRecord> kind, Func<TRecord, long, TSaved> describe,
        out IReadOnlyList<TSaved> records) where TRecord : class {
        var found = new List<TSaved>();
        var status = Access(false, false, LoginVaultStatus.Success, default, (database, cipher) =>
            Visit(kind, database, cipher, (record, revision) => {
                found.Add(describe(record, revision));
                return true;
            }));
        records = status == LoginVaultStatus.Success ? found : [];
        return status;
    }

    internal LoginVaultStatus Read<TRecord>(VaultAutofillKind<TRecord> kind, Guid id, long revision, out TRecord? record)
        where TRecord : class {
        TRecord? found = null;
        var status = Access(false, false, LoginVaultStatus.StaleRevision, default, (database, cipher) => {
            if (Row(database, id, revision) is not { } row) return LoginVaultStatus.StaleRevision;
            found = cipher.Open(kind, row);
            return found is null ? LoginVaultStatus.BadRecord : LoginVaultStatus.Success;
        });
        record = found;
        return status;
    }

    /// Whether the vault can be read and keeps nothing like `candidate` yet.
    internal bool CanOffer<TRecord>(VaultAutofillKind<TRecord> kind, TRecord candidate) where TRecord : class =>
        Access(false, false, LoginVaultStatus.Success, default, (database, cipher) =>
            Visit(kind, database, cipher, (saved, _) => !kind.IsSame(saved, candidate))) == LoginVaultStatus.Success;

    internal LoginVaultStatus Save<TRecord>(VaultAutofillKind<TRecord> kind, TRecord record, long revision, bool submitted = false)
        where TRecord : class {
        Guid id = kind.Id(record);
        if (id == Guid.Empty || revision < 0 || revision == long.MaxValue) return LoginVaultStatus.BadRecord;
        try {
            record = kind.Prepared(record);
        } catch (Rejected) {
            return LoginVaultStatus.BadRecord;
        }
        return Access(true, revision == 0, LoginVaultStatus.StaleRevision, default, (database, cipher) => {
            var existing = revision == 0 ? database.ReadLoginRow(id) : Row(database, id, revision);
            if (existing is null != (revision == 0)) return LoginVaultStatus.StaleRevision;
            var previous = existing is null ? null : cipher.Open(kind, existing);
            if (existing is not null && previous is null) return LoginVaultStatus.BadRecord;
            if (kind.NewAddress(record, previous) is { } named
                && (database.ReadLoginRow(named) is not { } address || cipher.Open(VaultAutofillKind.Address, address) is null))
                return LoginVaultStatus.StaleRevision;
            if (submitted) {
                var status = Visit(kind, database, cipher, (saved, _) => !kind.IsSame(saved, record));
                if (status != LoginVaultStatus.Success) return status;
            }
            var version = new LoginVaultRevision(id, Guid.Empty, revision + 1);
            var envelope = cipher.Seal(kind, version, record);
            if (existing is null) {
                if (!database.CanAddLogin(Guid.Empty)) return LoginVaultStatus.Unavailable;
                database.AddVaultRow(version, kind.RecordKind, envelope);
            } else {
                database.ReplaceVaultRow(version, kind.RecordKind, envelope);
            }
            return LoginVaultStatus.Success;
        });
    }

    internal LoginVaultStatus Remove<TRecord>(VaultAutofillKind<TRecord> kind, Guid id, long revision) where TRecord : class =>
        Access(true, false, LoginVaultStatus.StaleRevision, default, (database, cipher) => {
            if (Row(database, id, revision) is not { } row) return LoginVaultStatus.StaleRevision;
            if (cipher.Open(kind, row) is null) return LoginVaultStatus.BadRecord;
            database.RemoveLogin(id);
            return LoginVaultStatus.Success;
        });

    private static LoginVaultRow? Row(SqliteConnection database, Guid id, long revision) =>
        database.ReadLoginRow(id) is { } row && row.Version.Owner == Guid.Empty && row.Version.Revision == revision ? row : null;

    private static LoginVaultStatus Visit<TRecord>(VaultAutofillKind<TRecord> kind, SqliteConnection database, LoginVaultCipher cipher,
        Func<TRecord, long, bool> visit) where TRecord : class {
        var status = LoginVaultStatus.Success;
        database.VisitAutofillRows(kind.RecordKind, row => {
            if (cipher.Open(kind, row) is not { } record) {
                status = LoginVaultStatus.BadRecord;
                return false;
            }
            if (visit(record, row.Version.Revision)) return true;
            status = LoginVaultStatus.NoOffer;
            return false;
        });
        return status;
    }

    #endregion
}
