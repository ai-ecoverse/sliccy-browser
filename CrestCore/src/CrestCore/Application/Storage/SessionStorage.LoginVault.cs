using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class SessionStorage {
    #region Variables

    private LoginVault? hostedVault;
    private readonly Dictionary<Guid, VaultDeletionReceipt> completedVaultDeletions = [];

    /// The deletions an older version decided, taken back before the vault was
    /// known, which are recorded once it is.
    private IReadOnlyList<SpaceDeletionState> unrecordedDeletions = [];

    #endregion

    #region Actions - Vault deletion receipts

    /// The browser picks one root for the engine, session and vault. The
    /// receipt lives in the local checkpoint, which older cores preserve.
    internal (SessionState? Session, IReadOnlyList<VaultDeletionReceipt> Receipts) RegisterVaultRecovery(LoginVault vault) {
        lock (writing) {
            RequireOpen();
            hostedVault = vault;
            if (ledger.Session is { } session && unrecordedDeletions.Count > 0) {
                var changes = new LibraryChanges();
                LibraryEntry[] recorded = [.. unrecordedDeletions.Where(deletion => session.PendingDeletion(deletion.SpaceId) == deletion)
                    .Select(deletion => Receipt(vault, session, deletion))];
                foreach (var receipt in recorded) changes.Add(LibraryFile.Spaces, receipt);
                library.Commit(changes);
                foreach (var receipt in recorded) RecordReceipt(receipt);
                unrecordedDeletions = [];
            }
            return (ledger.Session, [.. writtenReceipts.Select(part => VaultDeletionReceipt.Decode(part.Key, part.Value))
                .OfType<VaultDeletionReceipt>()]);
        }
    }

    internal LoginVaultStatus FinishVaultDeletion(LoginVault vault, SessionState session, SpaceDeletionState deletion) {
        lock (writing) {
            RequireOpen();
            if (hostedVault != vault || ledger.Session is not { } persisted
                || persisted.PendingDeletion(deletion.SpaceId) != deletion) return LoginVaultStatus.Unavailable;
            var status = LoginVaultStatus.BadRecord;
            VaultDeletionReceipt? completed = null;
            library.Spaces.InTransaction(() => {
                string part = VaultDeletionReceipt.PartFor(deletion.Id);
                var bytes = ReadUnchangedReceipt(part);
                if (writtenReceipts.Any(entry => entry.Key != part && VaultDeletionReceipt.Decode(entry.Key, entry.Value)?.Space == deletion.SpaceId))
                    return false;
                // Earlier builds also omitted a receipt when no vault existed.
                // Without a receipt, absence permits only a no-op, never a new binding.
                if (bytes is null) {
                    status = vault.DeletionVaultId() is null ? LoginVaultStatus.Success : LoginVaultStatus.Unavailable;
                    return status == LoginVaultStatus.Success;
                }
                if (VaultDeletionReceipt.Decode(part, bytes) is not { } receipt || !receipt.MatchesPending(persisted, deletion)
                    || !receipt.MatchesPending(session, deletion)) return false;
                status = vault.FinishSpaceDeletions([receipt]);
                if (status != LoginVaultStatus.Success) return false;
                completed = receipt;
                return true;
            });
            if (completed is not null) completedVaultDeletions[deletion.Id] = completed;
            return status;
        }
    }

    internal bool ReplayVaultDeletions(LoginVault vault, IReadOnlyList<VaultDeletionReceipt> receipts) {
        lock (writing) {
            RequireOpen();
            bool replayed = false;
            library.Spaces.InTransaction(() => {
                foreach (var receipt in receipts) {
                    if (ReadUnchangedReceipt(receipt.Part) is not { } bytes || VaultDeletionReceipt.Decode(receipt.Part, bytes) != receipt)
                        throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
                }
                if (vault.FinishSpaceDeletions(receipts) != LoginVaultStatus.Success) return false;
                foreach (var receipt in receipts) library.Spaces.WriteEntries([Removed(receipt)]);
                replayed = true;
                return true;
            });
            if (replayed)
                foreach (var receipt in receipts) writtenReceipts.Remove(receipt.Part);
            return replayed;
        }
    }

    private byte[]? ReadUnchangedReceipt(string part) {
        var bytes = library.Spaces.ReadEntry(LibraryEntryKind.Receipt, part);
        writtenReceipts.TryGetValue(part, out var previous);
        if ((bytes is null) != (previous is null) || !bytes.AsSpan().SequenceEqual(previous))
            throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
        return bytes;
    }

    /// Captures accepted deletions in the transaction that saves their first
    /// pending state. Ordinary finish removes a receipt with the session save
    /// only after vault maintenance succeeds.
    private List<LibraryEntry> VaultDeletionReceipts(SessionState session) {
        var receipts = new List<LibraryEntry>();
        if (hostedVault is not { } vault) return receipts;
        receipts.AddRange(Begun(session).Select(deletion => Receipt(vault, session, deletion)));
        if (ledger.Session is not { } written || completedVaultDeletions.Count == 0) return receipts;
        foreach (var deletion in written.SpaceDeletions) {
            if (completedVaultDeletions.TryGetValue(deletion.Id, out var receipt) && session.Space(deletion.SpaceId) is null) {
                if (ReadUnchangedReceipt(receipt.Part) is not { } bytes || VaultDeletionReceipt.Decode(receipt.Part, bytes) != receipt)
                    throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
                receipts.Add(Removed(receipt));
            }
        }
        return receipts;
    }

    /// The deletions under way in `session` that the library does not hold yet.
    private IEnumerable<SpaceDeletionState> Begun(SessionState session) =>
        session.SpaceDeletions.Where(deletion => ledger.Session?.PendingDeletion(deletion.SpaceId)?.Id != deletion.Id);

    /// The row that records `deletion`, under way in `session`, for `vault`.
    private LibraryEntry Receipt(LoginVault vault, SessionState session, SpaceDeletionState deletion) {
        string part = VaultDeletionReceipt.PartFor(deletion.Id);
        if (ReadUnchangedReceipt(part) is not null)
            throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion operation is already recorded.");
        var retained = deletion.SuccessorId is { } successor ? session.Space(successor) : null;
        if (session.Space(deletion.SpaceId) is not { } source || deletion.SuccessorId.HasValue != (retained is not null))
            throw new StorageException(StorageFailure.Damaged, "The credential vault's successor profile could not be verified.");
        var receipt = new VaultDeletionReceipt(deletion.Id, vault.DeletionVaultId() ?? Guid.Empty, deletion.SpaceId, deletion.ProfileId,
            deletion.SuccessorId, retained?.ProfileId, source.ProfileId, retained?.OwnProfileId);
        return new(LibraryEntryKind.Receipt, "", receipt.Part, Place: 0, Uploads: false, receipt.Encode());
    }

    private static LibraryEntry Removed(VaultDeletionReceipt receipt) => LibraryEntry.Removed(LibraryEntryKind.Receipt, "", receipt.Part);

    private void RecordReceipt(LibraryEntry receipt) {
        if (receipt.Data is { } data) writtenReceipts[receipt.Key] = data;
        else writtenReceipts.Remove(receipt.Key);
    }

    private void ForgetCompletedVaultDeletions(SessionState session) {
        if (ledger.Session is not { } written || completedVaultDeletions.Count == 0) return;
        foreach (var deletion in written.SpaceDeletions)
            if (session.PendingDeletion(deletion.SpaceId)?.Id != deletion.Id)
                completedVaultDeletions.Remove(deletion.Id);
    }

    #endregion
}
