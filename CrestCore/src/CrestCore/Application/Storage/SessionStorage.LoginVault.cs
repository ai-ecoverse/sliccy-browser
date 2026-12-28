using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class SessionStorage {
    #region Variables

    private LoginVault? hostedVault;
    private readonly Dictionary<Guid, VaultDeletionReceipt> completedVaultDeletions = [];

    #endregion

    #region Actions - Vault deletion receipts

    /// The browser picks one root for the engine, session and vault. The
    /// receipt lives in the local checkpoint, which older cores preserve.
    internal (SessionState? Session, IReadOnlyList<VaultDeletionReceipt> Receipts) RegisterVaultRecovery(LoginVault vault) {
        lock (writing) {
            RequireOpen();
            hostedVault = vault;
            return (writtenSession, [.. writtenReceipts.Select(part => VaultDeletionReceipt.Decode(part.Key, part.Value))
                .OfType<VaultDeletionReceipt>()]);
        }
    }

    internal LoginVaultStatus FinishVaultDeletion(LoginVault vault, SessionState session, SpaceDeletionState deletion) {
        lock (writing) {
            RequireOpen();
            if (hostedVault != vault || writtenSession is not { } persisted
                || persisted.PendingDeletion(deletion.SpaceId) != deletion) return LoginVaultStatus.Unavailable;
            var status = LoginVaultStatus.BadRecord;
            VaultDeletionReceipt? completed = null;
            connection.InTransaction(() => {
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
            connection.InTransaction(() => {
                foreach (var receipt in receipts) {
                    if (ReadUnchangedReceipt(receipt.Part) is not { } bytes || VaultDeletionReceipt.Decode(receipt.Part, bytes) != receipt)
                        throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
                }
                if (vault.FinishSpaceDeletions(receipts) != LoginVaultStatus.Success) return false;
                foreach (var receipt in receipts) connection.Remove(receipt.Part);
                replayed = true;
                return true;
            });
            if (replayed)
                foreach (var receipt in receipts) RemoveWritten(receipt.Part);
            return replayed;
        }
    }

    private byte[]? ReadUnchangedReceipt(string part) {
        var bytes = connection.Read(part);
        writtenReceipts.TryGetValue(part, out var previous);
        if ((bytes is null) != (previous is null) || !bytes.AsSpan().SequenceEqual(previous))
            throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
        return bytes;
    }

    /// Captures accepted deletions in the transaction that saves their first
    /// pending state. Ordinary finish removes a receipt with the session save
    /// only after vault maintenance succeeds.
    private void WriteVaultDeletionReceipts(SessionState session, List<HashedPart> puts, List<string> removals) {
        if (hostedVault is not { } vault) return;
        var begun = session.SpaceDeletions.Where(deletion => writtenSession?.PendingDeletion(deletion.SpaceId)?.Id != deletion.Id).ToArray();
        if (begun.Length > 0) {
            var identity = vault.DeletionVaultId() ?? Guid.Empty;
            foreach (var deletion in begun) {
                string part = VaultDeletionReceipt.PartFor(deletion.Id);
                if (ReadUnchangedReceipt(part) is not null || puts.Any(put => put.Name == part))
                    throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion operation is already recorded.");
                var retained = deletion.SuccessorId is { } successor ? session.Space(successor) : null;
                if (session.Space(deletion.SpaceId) is not { } source || deletion.SuccessorId.HasValue != (retained is not null))
                    throw new StorageException(StorageFailure.Damaged, "The credential vault's successor profile could not be verified.");
                var receipt = new VaultDeletionReceipt(deletion.Id, identity, deletion.SpaceId, deletion.ProfileId,
                    deletion.SuccessorId, retained?.ProfileId, source.ProfileId, retained?.OwnProfileId);
                AddIfChanged(puts, new StoragePart(receipt.Part), receipt.Encode());
            }
        }

        if (writtenSession is null || completedVaultDeletions.Count == 0) return;
        foreach (var deletion in writtenSession.SpaceDeletions) {
            if (completedVaultDeletions.TryGetValue(deletion.Id, out var receipt) && session.Space(deletion.SpaceId) is null) {
                if (ReadUnchangedReceipt(receipt.Part) is not { } bytes || VaultDeletionReceipt.Decode(receipt.Part, bytes) != receipt)
                    throw new StorageException(StorageFailure.Damaged, "The credential vault's deletion receipt changed.");
                removals.Add(receipt.Part);
            }
        }
    }

    private void ForgetCompletedVaultDeletions(SessionState session) {
        if (writtenSession is null || completedVaultDeletions.Count == 0) return;
        foreach (var deletion in writtenSession.SpaceDeletions)
            if (session.PendingDeletion(deletion.SpaceId)?.Id != deletion.Id)
                completedVaultDeletions.Remove(deletion.Id);
    }

    #endregion
}
