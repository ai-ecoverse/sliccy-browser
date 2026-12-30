using System.Globalization;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.LoginFixtures;
using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

public sealed class LoginVaultSpaceDeletionTests {
    #region Actions - Hosted vault deletion

    [Fact]
    public void VaultMaintenanceRejectsAnUnattachedRootAndCanRetryWithTheSessionOwner() {
        using var profile = new LoginVaultProfile();
        using var other = new StorageDirectory();
        using var memory = new CrestApp();
        using var app = new CrestApp(new AppConfiguration(Path.Combine(profile.Root, "Crest"), DevicePlatform.Windows));
        Assert.Throws<ArgumentException>(() => memory.RegisterHostedLoginVault(profile.Root, profile.Protection));
        Assert.Throws<ArgumentException>(() => app.RegisterHostedLoginVault(other.Path, profile.Protection));
        app.RegisterHostedLoginVault(profile.Root, profile.Protection);
        app.RegisterHostedLoginVault(profile.Root, profile.Protection);
        Assert.Throws<ArgumentException>(() => app.RegisterHostedLoginVault(other.Path, profile.Protection));
        Assert.False(app.HasNativeLoginTestSession);
        Assert.False(File.Exists(profile.FilePath));
    }

    [Fact]
    public void SpaceDeletionKeepsItsAuthorityUntilTheVaultHandsOverOrErasesItsLogins() {
        using var profile = new LoginVaultProfile();
        var storage = Path.Combine(profile.Root, "Crest");
        using var app = new CrestApp(new AppConfiguration(storage, DevicePlatform.Windows));
        var vault = profile.Vault;
        app.RegisterHostedLoginVault(profile.Root, profile.Protection);
        Assert.False(app.HasNativeLoginTestSession);
        Assert.False(File.Exists(profile.FilePath));

        app.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
        var (workspace, _) = TestWorkspaces.OpenStored(app);
        var authority = app.Workspace(workspace);
        var sourceSpace = Assert.Single(authority.Current.Spaces).Id;
        var successor = Guid.NewGuid();
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, false, null, sourceSpace, [], RestoresTabs: true));
        app.Send(new CreateSpace(workspace, window, successor));

        var unrelated = Guid.NewGuid();
        app.Send(new CreateSpace(workspace, window, unrelated));

        var password = "invented-handover-password"u8.ToArray();
        const string note = "invented-handover-note";
        const string code = "otpauth://totp/Fixture?secret=JBSWY3DPEHPK3PXP";
        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "Fixture", null, 11, 12, null, 12, Notes: note, OneTimeCodeLink: code);
        var source = Assert.IsType<LoginVaultRevision>(vault.Create(sourceSpace, descriptor, password).Version);
        var existing = Assert.IsType<LoginVaultRevision>(vault.Create(successor, descriptor, "different"u8.ToArray()).Version);
        var orphan = Assert.IsType<LoginVaultRevision>(vault.Create(Guid.NewGuid(), descriptor, "unassigned"u8.ToArray()).Version);
        var billing = new AddressRecord(Guid.NewGuid(), "Fixture", "", "", "", "", ["12 Imaginary Lane"], "Example City",
            "", "00000", "US", "", "");
        var card = new CardRecord(Guid.NewGuid(), "Fixture", "Fixture", "4242424242424242", 8, 2029, null, billing.Id);
        Assert.Equal(LoginVaultStatus.Success, vault.Save(VaultAutofillKind.Address, billing, 0));
        Assert.Equal(LoginVaultStatus.Success, vault.Save(VaultAutofillKind.Card, card, 0));

        var shadow = TestWorkspaces.Opened(app.Send(new OpenWorkspace(WorkspaceKind.Persistent, authority.Current)));
        var shadowDeletion = Guid.NewGuid();
        app.Send(new BeginDeletingSpace(shadow, Guid.Empty, sourceSpace, shadowDeletion));
        foreach (var erased in app.Workspace(shadow).Current.PendingDeletion(sourceSpace)!.Erasing)
            app.Send(new DeleteProfileData(Guid.NewGuid(), erased, Ephemeral: false));
        app.Send(new FinishDeletingSpace(shadow, Guid.Empty, sourceSpace, shadowDeletion));
        Assert.Equal(source, Assert.Single(vault.Inventory([sourceSpace]).Entries).Version);

        app.Send(new JoinSpace(workspace, successor, sourceSpace));
        var operation = Guid.NewGuid();
        app.Send(new BeginDeletingSpace(workspace, window, sourceSpace, operation, successor));
        var finish = new FinishDeletingSpace(workspace, window, sourceSpace, operation);
        Assert.IsType<WrongDeletionOperation>(Assert.Throws<Rejected>(() => app.Send(finish with { OperationId = Guid.NewGuid() })).Rejection);

        LoginVaultHeader header;
        using (var database = profile.Connect()) {
            header = Assert.IsType<LoginVaultHeader>(database.ReadLoginVault());
            database.Execute("UPDATE vault_key SET wrapped_key = randomblob(length(wrapped_key))");
        }
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => app.Send(finish)).Rejection);
        Assert.NotNull(authority.Current.PendingDeletion(sourceSpace));
        using (var database = profile.Connect()) {
            Assert.Equal(source, database.ReadLoginRow(source.Id)?.Version);
            database.Execute($"UPDATE vault_key SET wrapped_key = X'{Convert.ToHexString(header.WrappedKey)}'");
        }

        app.Send(finish);
        Assert.Null(authority.Current.PendingDeletion(sourceSpace));
        var moved = source with { Owner = successor, Revision = source.Revision + 1 };
        var manager = new LoginManagement(app, profile.Reopen(), window);
        Assert.Equal(LoginVaultStatus.StaleRevision, manager.Read(unrelated, moved, (_, _) => throw new InvalidOperationException()));
        Assert.Equal(LoginVaultStatus.Success, manager.Read(successor, moved, (received, bytes) => {
            Assert.Equal(descriptor, received);
            Assert.True(bytes.SequenceEqual(password));
            return LoginVaultStatus.Success;
        }));
        Assert.Equal(LoginVaultStatus.Success, vault.Read(existing, (_, bytes) => bytes.SequenceEqual("different"u8)
            ? LoginVaultStatus.Success : LoginVaultStatus.BadRecord));
        var remove = Guid.NewGuid();
        app.Send(new BeginDeletingSpace(workspace, window, successor, remove));
        EraseProfiles(app, authority.Current.PendingDeletion(successor)!);
        var erase = new FinishDeletingSpace(workspace, window, successor, remove);
        using var checkpoint = SqliteConnection.Open(Path.Combine(storage, Library.DirectoryName, LibraryFile.Spaces.FileName), Sqlite.OpenReadWrite);
        var part = VaultDeletionReceipt.PartFor(remove);
        var proof = checkpoint.ReadEntry(LibraryEntryKind.Receipt, part)!;
        var receipt = Assert.IsType<VaultDeletionReceipt>(VaultDeletionReceipt.Decode(part, proof));
        var backup = profile.FilePath + ".original";
        File.Move(profile.FilePath, backup);
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => app.Send(erase)).Rejection);
        var replacement = Assert.IsType<LoginVaultRevision>(vault.Create(successor, descriptor, password).Version);
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => app.Send(erase)).Rejection);
        Assert.Equal(remove, authority.Current.PendingDeletion(successor)?.Id);
        Assert.Equal(proof, checkpoint.ReadEntry(LibraryEntryKind.Receipt, part));
        Assert.Equal(replacement, Assert.Single(vault.Inventory([successor]).Entries).Version);
        File.Move(backup, profile.FilePath, overwrite: true);

        checkpoint.WriteEntries([new(LibraryEntryKind.Receipt, "", part, 0, false, (receipt with { Profile = Guid.NewGuid() }).Encode())]);
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => app.Send(erase)).Rejection);
        Assert.Equal(remove, authority.Current.PendingDeletion(successor)?.Id);
        Assert.Equal(2, vault.Inventory([successor]).Entries.Count);
        checkpoint.WriteEntries([new(LibraryEntryKind.Receipt, "", part, 0, false, proof)]);
        using (var database = profile.Connect())
            database.Execute("UPDATE vault_key SET wrapped_key = randomblob(length(wrapped_key))");
        app.Send(erase);
        Assert.Null(checkpoint.ReadEntry(LibraryEntryKind.Receipt, part));

        using var kept = profile.Connect();
        Assert.Null(kept.ReadLoginRow(source.Id));
        Assert.Null(kept.ReadLoginRow(existing.Id));
        Assert.Equal(orphan, kept.ReadLoginRow(orphan.Id)?.Version);
        Assert.Equal(Guid.Empty, kept.ReadLoginRow(billing.Id)?.Version.Owner);
        Assert.Equal(Guid.Empty, kept.ReadLoginRow(card.Id)?.Version.Owner);
        Assert.Equal(header.Id, kept.ReadLoginVault()?.Id);
    }

    [Fact]
    public void PendingSuccessionCrossesTheAdmissionLimitAndRetriesAfterTheSessionSaveFails() {
        using var profile = new LoginVaultProfile();
        var storage = Path.Combine(profile.Root, "Crest");
        var configuration = new AppConfiguration(storage, DevicePlatform.Windows);
        var firstSuccessor = Guid.NewGuid();
        var finalSuccessor = Guid.NewGuid();
        var firstOperation = Guid.NewGuid();
        var secondOperation = Guid.NewGuid();
        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "First", null, 11, 12, null, 12);
        var password = "invented-chain-password"u8.ToArray();
        var vault = profile.Vault;
        Guid sourceSpace;
        LoginVaultRevision source;
        List<LoginVaultRevision> full = [];
        var final = Assert.IsType<LoginVaultRevision>(vault.Create(finalSuccessor, descriptor with { Username = "Final" }, password).Version);
        var orphan = Assert.IsType<LoginVaultRevision>(vault.Create(Guid.NewGuid(), descriptor, password).Version);
        using (var app = new CrestApp(configuration)) {
            app.RegisterHostedLoginVault(profile.Root, profile.Protection);
            app.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
            var (workspace, _) = TestWorkspaces.OpenStored(app);
            var authority = app.Workspace(workspace);
            sourceSpace = Assert.Single(authority.Current.Spaces).Id;
            var window = Guid.NewGuid();
            app.Send(new OpenWindow(window, workspace, false, null, sourceSpace, [], RestoresTabs: true));
            app.Send(new CreateSpace(workspace, window, firstSuccessor));
            app.Send(new CreateSpace(workspace, window, finalSuccessor));
            app.Send(new JoinSpace(workspace, firstSuccessor, sourceSpace));
            app.Send(new JoinSpace(workspace, finalSuccessor, sourceSpace));
            source = Assert.IsType<LoginVaultRevision>(vault.Create(sourceSpace, descriptor, password).Version);
            for (int index = 0; index < LoginVault.MaximumRecordsPerSpace; index++) {
                var saved = descriptor with { Username = index.ToString(CultureInfo.InvariantCulture) };
                full.Add(Assert.IsType<LoginVaultRevision>(vault.Create(firstSuccessor, saved, password).Version));
            }
            Assert.Equal(LoginVaultStatus.Unavailable, vault.Create(firstSuccessor, descriptor, password).Status);

            app.Send(new BeginDeletingSpace(workspace, window, sourceSpace, firstOperation, firstSuccessor));
            var began = Assert.Single(app.Send(new BeginDeletingSpace(workspace, window, firstSuccessor, secondOperation, finalSuccessor))
                .OfType<SpaceDeletionBegan>());
            Assert.Equal((window, firstSuccessor, secondOperation), (began.WindowId, began.SpaceId, Assert.Single(began.OperationIds)));
            var queued = app.Query(new SpaceDeletionQueue(workspace));
            Assert.Equal([firstOperation], queued.Where(entry => entry.Ready).Select(entry => entry.Deletion.Id));
            Assert.Equal([secondOperation], queued.Where(entry => !entry.Ready).Select(entry => entry.Deletion.Id));
            EraseProfiles(app, authority.Current.PendingDeletion(sourceSpace)!);
            EraseProfiles(app, authority.Current.PendingDeletion(firstSuccessor)!);
            Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() =>
                app.Send(new FinishDeletingSpace(workspace, window, firstSuccessor, secondOperation))).Rejection);
            Assert.Equal(final, Assert.Single(vault.Inventory([finalSuccessor]).Entries).Version);

            // The database commit succeeds while the session checkpoint save fails.
            RefuseWrites(storage, "core");
            var before = authority.Revision;
            Assert.IsType<SaveFailed>(Assert.Throws<Rejected>(() =>
                app.Send(new FinishDeletingSpace(workspace, window, sourceSpace, firstOperation))).Rejection);
            Assert.Equal(before, authority.Revision);
            Assert.Equal(firstOperation, authority.Current.PendingDeletion(sourceSpace)?.Id);
            Assert.Empty(vault.Inventory([sourceSpace]).Entries);
            using (var persisted = profile.Connect())
                Assert.Equal(source with { Owner = firstSuccessor, Revision = 2 }, persisted.ReadLoginRow(source.Id)?.Version);
            AcceptWrites(storage);
        }

        using var restarted = new CrestApp(configuration);
        vault = profile.Reopen();
        restarted.RegisterHostedLoginVault(profile.Root, profile.Protection);
        var (reopened, _) = TestWorkspaces.OpenStored(restarted);
        var restored = restarted.Workspace(reopened);
        Assert.Equal(firstOperation, restored.Current.PendingDeletion(sourceSpace)?.Id);
        Assert.Equal(secondOperation, restored.Current.PendingDeletion(firstSuccessor)?.Id);
        var reopenedWindow = Guid.NewGuid();
        restarted.Send(new OpenWindow(reopenedWindow, reopened, false, null, finalSuccessor, [], RestoresTabs: true));
        EraseProfiles(restarted, restored.Current.PendingDeletion(sourceSpace)!);
        EraseProfiles(restarted, restored.Current.PendingDeletion(firstSuccessor)!);
        restarted.Send(new FinishDeletingSpace(reopened, reopenedWindow, sourceSpace, firstOperation));
        Assert.Equal(secondOperation, Assert.Single(restarted.Query(new SpaceDeletionQueue(reopened)), entry => entry.Ready).Deletion.Id);

        var second = new FinishDeletingSpace(reopened, reopenedWindow, firstSuccessor, secondOperation);
        byte[] lastEnvelope;
        // Refusal late in the second handover must roll back earlier batches.
        using (var database = profile.Connect()) {
            lastEnvelope = Assert.IsType<LoginVaultRow>(database.ReadLoginRow(full[^1].Id)).Envelope;
            database.ReplaceLogin(full[^1], [1]);
        }
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => restarted.Send(second)).Rejection);
        Assert.Equal(final, Assert.Single(vault.Inventory([finalSuccessor]).Entries).Version);
        Assert.Equal(LoginVault.MaximumRecordsPerSpace + 1, vault.Inventory([firstSuccessor]).Entries.Count);
        using (var database = profile.Connect()) database.ReplaceLogin(full[^1], lastEnvelope);
        restarted.Send(second);

        Assert.Empty(restored.Current.SpaceDeletions);
        Assert.False(restarted.HasNativeLoginTestSession);
        var transferredTwice = source with { Owner = finalSuccessor, Revision = 3 };
        var inventory = vault.Inventory([finalSuccessor]);
        Assert.Equal(LoginVaultStatus.Success, inventory.Status);
        Assert.True(inventory.Entries.Select(entry => entry.Version).ToHashSet().SetEquals(
            [final, transferredTwice, .. full.Select(row => row with { Owner = finalSuccessor, Revision = 2 })]));
        Assert.Empty(vault.Inventory([sourceSpace, firstSuccessor]).Entries);
        Assert.Equal(orphan, Assert.Single(vault.Inventory([orphan.Owner]).Entries).Version);

        var manager = new LoginManagement(restarted, vault, reopenedWindow);
        Assert.Equal(LoginVaultStatus.Success, manager.Read(finalSuccessor, transferredTwice, (found, bytes) => {
            Assert.Equal(descriptor, found);
            Assert.True(bytes.SequenceEqual(password));
            return LoginVaultStatus.Success;
        }));
        Assert.Equal(LoginVaultStatus.Unavailable, vault.Create(finalSuccessor, descriptor, password).Status);
        Assert.Equal(LoginVaultStatus.Success, vault.Move([transferredTwice], finalSuccessor));
        var replacement = new CredentialImportCandidate(2, descriptor.Username, null, "invented-import-password", null, null,
            CredentialImportEffect.Replaces);
        var versions = inventory.Entries.Select(entry => entry.Version).ToArray();
        Assert.Equal(LoginVaultStatus.Unavailable, vault.Import(finalSuccessor, versions,
            [new(descriptor.Origin, null, replacement)], 13));
        Assert.Equal(LoginVaultStatus.Success, vault.Import(finalSuccessor, versions,
            [new(descriptor.Origin, source.Id, replacement)], 13));
        Assert.Equal(LoginVaultStatus.Success, manager.Read(finalSuccessor, transferredTwice with { Revision = 4 }, (_, bytes) => {
            Assert.True(bytes.SequenceEqual("invented-import-password"u8));
            return LoginVaultStatus.Success;
        }));

        restarted.Send(new OpenTab(reopened, reopenedWindow, finalSuccessor, Guid.NewGuid(),
            new TabContent(null, NativeView.Settings, null), TabPlacement.Current, null, Shows: true, TabOpening.Beside));
        var fileSpace = Assert.IsType<LoginFileSpace>(manager.FileSpace(finalSuccessor, importing: false));
        var export = Assert.IsType<CredentialExportFile>(manager.Export(finalSuccessor, fileSpace.Profile, []));
        Assert.Equal(LoginVault.MaximumRecordsPerSpace + 2, CredentialFile.Read(export.Contents).Credentials.Count);
    }

    [Theory]
    [InlineData(false, false, false)]
    [InlineData(false, true, false)]
    [InlineData(true, false, false)]
    [InlineData(false, false, true)]
    public void ReturningToAVaultBuildReplaysOnlyItsVerifiedDeletionChains(bool terminalErasure, bool legacyReceipts, bool changedProfile) {
        using var directory = new StorageDirectory();
        using var profile = new LoginVaultProfile();
        var configuration = new AppConfiguration(Path.Combine(directory.Path, "Crest"), DevicePlatform.Windows);
        var vault = new LoginVault(directory.Path, profile.Protection);
        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "Fixture", null, 11, 12, null, 12);
        var successor = Guid.NewGuid();
        var final = Guid.NewGuid();
        var purged = Guid.NewGuid();
        var handoverId = Guid.NewGuid();
        var continuationId = Guid.NewGuid();
        var erasureId = Guid.NewGuid();
        var orphan = Assert.IsType<LoginVaultRevision>(vault.Create(Guid.NewGuid(), descriptor, "orphan"u8.ToArray()).Version);
        LoginVaultRevision original;
        LoginVaultRevision second;
        using (var app = new CrestApp(configuration)) {
            app.RegisterHostedLoginVault(directory.Path, profile.Protection);
            app.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
            var (workspace, _) = TestWorkspaces.OpenStored(app);
            var source = Assert.Single(app.Workspace(workspace).Current.Spaces).Id;
            var window = Guid.NewGuid();
            app.Send(new OpenWindow(window, workspace, false, null, source, [], RestoresTabs: true));
            app.Send(new CreateSpace(workspace, window, successor));
            app.Send(new CreateSpace(workspace, window, final));
            app.Send(new CreateSpace(workspace, window, purged));
            app.Send(new JoinSpace(workspace, successor, source));
            if (!terminalErasure) app.Send(new JoinSpace(workspace, final, source));
            original = Assert.IsType<LoginVaultRevision>(vault.Create(source, descriptor, "handover"u8.ToArray()).Version);
            second = Assert.IsType<LoginVaultRevision>(vault.Create(successor, descriptor, "continuation"u8.ToArray()).Version);
            Assert.NotNull(vault.Create(purged, descriptor, "purged"u8.ToArray()).Version);
            app.Send(new BeginDeletingSpace(workspace, window, source, handoverId, successor));
            app.Send(new BeginDeletingSpace(workspace, window, successor, continuationId, terminalErasure ? null : final));
            app.Send(new BeginDeletingSpace(workspace, window, purged, erasureId));
        }

        using (var rollback = new CrestApp(configuration)) {
            // A core without vault hosting still finishes and saves the session.
            var (workspace, _) = TestWorkspaces.OpenStored(rollback);
            var authority = rollback.Workspace(workspace);
            foreach (var deletion in authority.Current.SpaceDeletions) {
                EraseProfiles(rollback, deletion);
                rollback.Send(new FinishDeletingSpace(workspace, Guid.Empty, deletion.SpaceId, deletion.Id));
            }
            Assert.Empty(authority.Current.SpaceDeletions);
        }
        Assert.Equal(original, Assert.Single(vault.Inventory([original.Owner]).Entries).Version);
        Assert.Single(vault.Inventory([purged]).Entries);

        using var checkpoint = SqliteConnection.Open(Path.Combine(configuration.StorageDirectory!, Library.DirectoryName, LibraryFile.Spaces.FileName), Sqlite.OpenReadWrite);
        var firstPart = VaultDeletionReceipt.PartFor(handoverId);
        var secondPart = VaultDeletionReceipt.PartFor(continuationId);
        var erasurePart = VaultDeletionReceipt.PartFor(erasureId);
        if (legacyReceipts) {
            foreach (var part in new[] { firstPart, secondPart }) {
                var receipt = Assert.IsType<VaultDeletionReceipt>(VaultDeletionReceipt.Decode(part, checkpoint.ReadEntry(LibraryEntryKind.Receipt, part)!));
                checkpoint.WriteEntries([new(LibraryEntryKind.Receipt, "", part, 0, false, (receipt with { BrowsingProfile = null, SuccessorOwnProfile = null }).Encode())]);
            }
        }
        if (changedProfile) {
            var receipt = Assert.IsType<VaultDeletionReceipt>(VaultDeletionReceipt.Decode(firstPart, checkpoint.ReadEntry(LibraryEntryKind.Receipt, firstPart)!));
            checkpoint.WriteEntries([new(LibraryEntryKind.Receipt, "", firstPart, 0, false, (receipt with { SuccessorOwnProfile = Guid.NewGuid() }).Encode())]);
        }
        checkpoint.Execute($"CREATE TRIGGER refuse_retirement BEFORE DELETE ON library_entry WHEN OLD.key = '{secondPart}' "
            + "BEGIN SELECT RAISE(ABORT, 'refused'); END");

        for (int launch = 0; launch < 3; launch++) {
            using var returned = new CrestApp(configuration);
            returned.RegisterHostedLoginVault(directory.Path, profile.Protection);
            Assert.False(returned.HasNativeLoginTestSession);
            Assert.Empty(vault.Inventory([purged]).Entries);
            Assert.Null(checkpoint.ReadEntry(LibraryEntryKind.Receipt, erasurePart));
            if (changedProfile) {
                Assert.Equal(original, Assert.Single(vault.Inventory([original.Owner]).Entries).Version);
                Assert.Equal(second, Assert.Single(vault.Inventory([successor]).Entries).Version);
                Assert.Empty(vault.Inventory([final]).Entries);
            } else {
                Assert.Empty(vault.Inventory([original.Owner, successor]).Entries);
                if (terminalErasure) Assert.Empty(vault.Inventory([final]).Entries);
                else {
                    Assert.Equal(2, vault.Inventory([final]).Entries.Count);
                    Assert.Equal(LoginVaultStatus.Success, vault.Read(original with { Owner = final, Revision = 3 }, (_, bytes) =>
                        bytes.SequenceEqual("handover"u8) ? LoginVaultStatus.Success : LoginVaultStatus.BadRecord));
                    Assert.Equal(LoginVaultStatus.Success, vault.Read(second with { Owner = final, Revision = 2 }, (_, bytes) =>
                        bytes.SequenceEqual("continuation"u8) ? LoginVaultStatus.Success : LoginVaultStatus.BadRecord));
                }
            }
            Assert.Equal(orphan, Assert.Single(vault.Inventory([orphan.Owner]).Entries).Version);
            Assert.Equal(launch == 0 || changedProfile, checkpoint.ReadEntry(LibraryEntryKind.Receipt, firstPart) is not null);
            Assert.Equal(launch == 0 || changedProfile, checkpoint.ReadEntry(LibraryEntryKind.Receipt, secondPart) is not null);
            if (launch == 0) checkpoint.Execute("DROP TRIGGER refuse_retirement");
        }
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void SuccessionAcrossFirstVaultUseSkipsOnlyTheNoDataOperation(bool rollback) {
        using var profile = new LoginVaultProfile();
        var configuration = new AppConfiguration(Path.Combine(profile.Root, "Crest"), DevicePlatform.Windows);
        var successor = Guid.NewGuid();
        var final = Guid.NewGuid();
        var firstOperation = Guid.NewGuid();
        var secondOperation = Guid.NewGuid();
        var firstPart = VaultDeletionReceipt.PartFor(firstOperation);
        var secondPart = VaultDeletionReceipt.PartFor(secondOperation);
        var vault = profile.Vault;
        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "Fixture", null, 11, 12, null, 12);
        LoginVaultRevision skipped;
        LoginVaultRevision moved;
        using (var app = new CrestApp(configuration)) {
            app.RegisterHostedLoginVault(profile.Root, profile.Protection);
            app.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
            var (workspace, _) = TestWorkspaces.OpenStored(app);
            var source = Assert.Single(app.Workspace(workspace).Current.Spaces).Id;
            foreach (var member in new[] { successor, final }) {
                app.Send(new CreateSpace(workspace, Guid.Empty, member));
                app.Send(new JoinSpace(workspace, member, source));
            }
            app.Send(new BeginDeletingSpace(workspace, Guid.Empty, source, firstOperation, successor));
            Assert.False(File.Exists(profile.FilePath));
            moved = Assert.IsType<LoginVaultRevision>(vault.Create(successor, descriptor, "move-once"u8.ToArray()).Version);
            // A later row cannot belong to an operation that found no vault.
            skipped = Assert.IsType<LoginVaultRevision>(vault.Create(source, descriptor, "skip"u8.ToArray()).Version);
            app.Send(new BeginDeletingSpace(workspace, Guid.Empty, successor, secondOperation, final));
        }

        using var checkpoint = SqliteConnection.Open(Path.Combine(configuration.StorageDirectory!, Library.DirectoryName, LibraryFile.Spaces.FileName), Sqlite.OpenReadWrite);
        Assert.Equal(Guid.Empty, VaultDeletionReceipt.Decode(firstPart, checkpoint.ReadEntry(LibraryEntryKind.Receipt, firstPart)!)?.Vault);
        Assert.Equal(vault.DeletionVaultId(), VaultDeletionReceipt.Decode(secondPart, checkpoint.ReadEntry(LibraryEntryKind.Receipt, secondPart)!)?.Vault);
        using (var finishing = new CrestApp(configuration)) {
            if (!rollback) finishing.RegisterHostedLoginVault(profile.Root, profile.Protection);
            var (workspace, _) = TestWorkspaces.OpenStored(finishing);
            var authority = finishing.Workspace(workspace);
            foreach (var deletion in authority.Current.SpaceDeletions) {
                EraseProfiles(finishing, deletion);
                finishing.Send(new FinishDeletingSpace(workspace, Guid.Empty, deletion.SpaceId, deletion.Id));
            }
            Assert.Empty(authority.Current.SpaceDeletions);
        }

        if (rollback) {
            Assert.Equal(moved, Assert.Single(vault.Inventory([successor]).Entries).Version);
            checkpoint.Execute($"CREATE TRIGGER refuse_retirement BEFORE DELETE ON library_entry WHEN OLD.key = '{secondPart}' "
                + "BEGIN SELECT RAISE(ABORT, 'refused'); END");
        }
        for (int launch = 0; launch < 3; launch++) {
            using var returned = new CrestApp(configuration);
            returned.RegisterHostedLoginVault(profile.Root, profile.Protection);
            Assert.False(returned.HasNativeLoginTestSession);
            Assert.Empty(vault.Inventory([successor]).Entries);
            Assert.Equal(skipped, Assert.Single(vault.Inventory([skipped.Owner]).Entries).Version);
            Assert.Equal(moved with { Owner = final, Revision = 2 }, Assert.Single(vault.Inventory([final]).Entries).Version);
            Assert.Equal(LoginVaultStatus.Success, vault.Read(moved with { Owner = final, Revision = 2 }, (_, bytes) =>
                bytes.SequenceEqual("move-once"u8) ? LoginVaultStatus.Success : LoginVaultStatus.BadRecord));
            Assert.Equal(rollback && launch == 0, checkpoint.ReadEntry(LibraryEntryKind.Receipt, firstPart) is not null);
            Assert.Equal(rollback && launch == 0, checkpoint.ReadEntry(LibraryEntryKind.Receipt, secondPart) is not null);
            if (rollback && launch == 0) checkpoint.Execute("DROP TRIGGER refuse_retirement");
        }
    }

    [Fact]
    public void StartingADeletionRequiresTheIdentityOfAnExistingVault() {
        using var directory = new StorageDirectory();
        using var profile = new LoginVaultProfile();
        var storage = Path.Combine(directory.Path, "Crest");
        var vaultPath = Path.Combine(directory.Path, LoginVault.FileName);
        using var app = new CrestApp(new AppConfiguration(storage, DevicePlatform.Windows));
        app.RegisterHostedLoginVault(directory.Path, profile.Protection);
        app.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
        var (workspace, _) = TestWorkspaces.OpenStored(app);
        var authority = app.Workspace(workspace);
        var source = Assert.Single(authority.Current.Spaces).Id;
        var window = Guid.NewGuid();
        app.Send(new OpenWindow(window, workspace, false, null, source, [], RestoresTabs: true));
        using var checkpoint = SqliteConnection.OpenStored(Path.Combine(storage, Library.DirectoryName, LibraryFile.Spaces.FileName));
        var vault = new LoginVault(directory.Path, profile.Protection);
        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "Fixture", null, 11, 12, null, 12);

        foreach (bool emptyFile in new[] { false, true }) {
            if (emptyFile) File.WriteAllBytes(vaultPath, []);
            var target = Guid.NewGuid();
            var operation = Guid.NewGuid();
            app.Send(new CreateSpace(workspace, window, target));
            app.Send(new BeginDeletingSpace(workspace, window, target, operation));
            Assert.Equal(operation, authority.Current.PendingDeletion(target)?.Id);
            var emptyPart = VaultDeletionReceipt.PartFor(operation);
            Assert.Equal(Guid.Empty, VaultDeletionReceipt.Decode(emptyPart, checkpoint.ReadEntry(LibraryEntryKind.Receipt, emptyPart)!)?.Vault);
            Assert.Equal(emptyFile, File.Exists(vaultPath));
            var unrelated = emptyFile ? vault.Create(source, descriptor, "initialized-later"u8.ToArray()).Version : null;
            EraseProfiles(app, authority.Current.PendingDeletion(target)!);
            app.Send(new FinishDeletingSpace(workspace, window, target, operation));
            Assert.Null(checkpoint.ReadEntry(LibraryEntryKind.Receipt, emptyPart));
            if (emptyFile) {
                Assert.NotNull(unrelated);
                Assert.Equal(unrelated, Assert.Single(vault.Inventory([source]).Entries).Version);
            }
        }

        var successor = Guid.NewGuid();
        app.Send(new CreateSpace(workspace, window, successor));
        app.Send(new JoinSpace(workspace, successor, source));
        var beginning = new BeginDeletingSpace(workspace, window, source, Guid.NewGuid(), successor);
        var before = authority.Revision;
        using (var busy = SqliteConnection.Open(vaultPath, Sqlite.OpenReadWrite)) {
            busy.Execute("BEGIN EXCLUSIVE");
            Assert.IsType<SaveFailed>(Assert.Throws<Rejected>(() => app.Send(beginning)).Rejection);
            Assert.Equal(before, authority.Revision);
            Assert.Null(authority.Current.PendingDeletion(source));
            Assert.Null(checkpoint.ReadEntry(LibraryEntryKind.Receipt, VaultDeletionReceipt.PartFor(beginning.OperationId)));
            busy.Execute("ROLLBACK");
        }

        app.Send(beginning);
        Assert.Equal(beginning.OperationId, authority.Current.PendingDeletion(source)?.Id);
        var part = VaultDeletionReceipt.PartFor(beginning.OperationId);
        var receipt = Assert.IsType<VaultDeletionReceipt>(VaultDeletionReceipt.Decode(part, checkpoint.ReadEntry(LibraryEntryKind.Receipt, part)!));
        Assert.Equal(source, receipt.Space);
        Assert.Equal(successor, receipt.Successor);
    }

    [Fact]
    public void AReceiptlessLegacyDeletionCannotClaimAnInitializedVault() {
        using var profile = new LoginVaultProfile();
        var configuration = new AppConfiguration(Path.Combine(profile.Root, "Crest"), DevicePlatform.Windows);
        var target = Guid.NewGuid();
        var operation = Guid.NewGuid();
        using (var older = new CrestApp(configuration)) {
            older.Send(new AdoptLegacySession(new(null, null, [], null), Seed: null));
            var (workspace, _) = TestWorkspaces.OpenStored(older);
            older.Send(new CreateSpace(workspace, Guid.Empty, target));
            older.Send(new BeginDeletingSpace(workspace, Guid.Empty, target, operation));
        }

        var descriptor = new LoginVaultDescriptor(VaultLoginOrigin, "Fixture", null, 11, 12, null, 12);
        var row = Assert.IsType<LoginVaultRevision>(profile.Vault.Create(target, descriptor, "synthetic"u8.ToArray()).Version);
        using var returned = new CrestApp(configuration);
        returned.RegisterHostedLoginVault(profile.Root, profile.Protection);
        var (reopened, _) = TestWorkspaces.OpenStored(returned);
        var authority = returned.Workspace(reopened);
        EraseProfiles(returned, authority.Current.PendingDeletion(target)!);
        var finish = new FinishDeletingSpace(reopened, Guid.Empty, target, operation);
        Assert.IsType<SpaceDataNotErased>(Assert.Throws<Rejected>(() => returned.Send(finish)).Rejection);
        Assert.Equal(operation, authority.Current.PendingDeletion(target)?.Id);
        Assert.Equal(row, Assert.Single(profile.Vault.Inventory([target]).Entries).Version);

        File.Move(profile.FilePath, profile.FilePath + ".saved");
        returned.Send(finish);
        Assert.Null(authority.Current.PendingDeletion(target));
        Assert.False(File.Exists(profile.FilePath));
    }

    private static void EraseProfiles(CrestApp app, SpaceDeletionState deletion) {
        foreach (var profile in deletion.Erasing)
            app.Send(new DeleteProfileData(Guid.NewGuid(), profile, Ephemeral: false));
    }

    #endregion
}
