using CrestCore.Contracts;

namespace CrestCore.Application;

#region Types

/// One saved address or card a prompt offers, named only as the prompt may show it.
internal sealed record AutofillChoice(Guid Handle, string Label, string? Detail);

internal delegate LoginVaultStatus AutofillSink(LoginFormTarget form, int focused, IReadOnlyList<AutofillValue> values);

#endregion

/// Profile-wide capture and fill of one kind of saved record, bound to the
/// same active page scope as logins. A fill answers one offer, for one field
/// of one document.
internal abstract class HostedAutofillSession<TRecord>(CrestApp app, LoginVault vault, Guid windowId, LoginManagement settings,
    VaultAutofillKind<TRecord> kind, AutofillSectionKind section) where TRecord : class {
    #region Variables

    protected CrestApp App => app;
    protected LoginVault Vault => vault;
    protected LoginManagement Settings => settings;
    protected StandaloneContext Now => new(app.Clock.Now);

    /// Whether a fill waits for the person to verify themselves.
    protected abstract bool NeedsVerification { get; }

    private FillRequest? fill;
    private SaveRequest? save;
    private Timer? saveExpiry;

    #endregion

    #region Abstract Methods

    /// The saved records the focused field can take, in the order the prompt lists them.
    protected abstract IReadOnlyList<FillChoice> Choices(IReadOnlyList<FormField> fields, int focused);

    protected abstract IReadOnlyList<AutofillValue> Plan(IReadOnlyList<FormField> fields, int focused, TRecord record);

    /// The new record a submitted form holds, or null when it holds none worth keeping.
    protected abstract TRecord? Captured(LoginPageReport report, CredentialFormFacts facts);

    /// What the save prompt may show of `record`.
    protected abstract string? SaveDetail(TRecord record);

    #endregion

    #region Actions - Settings

    internal LoginVaultStatus Save(TRecord record, long revision) {
        lock (app.Gate) {
            return settings.ShowsSettings() ? vault.Save(kind, record, revision) : LoginVaultStatus.NoOffer;
        }
    }

    internal LoginVaultStatus Delete(Guid id, long revision) {
        lock (app.Gate) {
            return settings.ShowsSettings() ? vault.Remove(kind, id, revision) : LoginVaultStatus.NoOffer;
        }
    }

    #endregion

    #region Actions - Filling

    internal IReadOnlyList<AutofillChoice> OfferFill(LoginPageContext page, LoginFormTarget target, CredentialFormFacts facts) {
        lock (app.Gate) {
            fill = null;
            if (!page.HasTrustedInput || Scope(page, CredentialUse.Fill) is not { } scope || facts.FocusedField is not int focused
                || AutofillSection.Understand(facts.Fields, focused)?.Kind != section)
                return [];
            var choices = Choices(facts.Fields, focused);
            if (choices.Count == 0) return [];
            fill = new(new(scope, page.PageId, page.Frame.Id), target, facts.Fields, focused, choices);
            return [.. choices.Select(choice => choice.Shown)];
        }
    }

    internal LoginVaultStatus Fill(LoginPageContext page, Guid handle, bool verified, AutofillSink sink) {
        lock (app.Gate) {
            var request = fill;
            fill = null;
            if (NeedsVerification && !verified || !page.HasTrustedInput || request is null
                || !request.Page.Matches(page, Scope(page, CredentialUse.Fill))
                || request.Choices.FirstOrDefault(choice => choice.Shown.Handle == handle) is not { } choice)
                return LoginVaultStatus.StaleRevision;
            var status = vault.Read(kind, choice.Id, choice.Revision, out var record);
            if (status != LoginVaultStatus.Success || record is null) return status;
            var values = Plan(request.Fields, request.Focused, record);
            return values.Count == 0 ? LoginVaultStatus.NoOffer : sink(request.Form, request.Focused, values);
        }
    }

    #endregion

    #region Actions - Saving a submitted form

    internal bool Capture(LoginPageContext page, CredentialFormFacts facts, LoginPageReport report) {
        lock (app.Gate) {
            if (!page.HasTrustedInput || facts.Submission?.SendsForm != true || Scope(page, CredentialUse.OfferSave) is not { } scope
                || Captured(report, facts) is not { } record || !vault.CanOffer(kind, record))
                return false;
            if (save is { } previous && previous.Page.Matches(page, scope) && kind.IsSame(previous.Record, record)) return false;
            save = new(new(scope, page.PageId, page.Frame.Id), record,
                new(scope.Origin, app.Clock.Now.ToUnixTimeMilliseconds() / 1000d), Guid.NewGuid());
            saveExpiry?.Dispose();
            Guid id = kind.Id(record);
            saveExpiry = new(_ => Expire(id), null, TimeSpan.FromSeconds(CredentialPendingCandidate.Lifetime),
                Timeout.InfiniteTimeSpan);
            fill = null;
            return true;
        }
    }

    internal AutofillChoice? SaveOffer(LoginPageContext page) {
        lock (app.Gate) {
            if (save is not { } current || !CanKeep(page, current)) {
                ClearSave();
                return null;
            }
            if (current.Page.DocumentId != page.Frame.Id) {
                current = current with { Page = current.Page with { DocumentId = page.Frame.Id }, Handle = Guid.NewGuid() };
                save = current;
            }
            return new(current.Handle, "Save", SaveDetail(current.Record));
        }
    }

    internal LoginVaultStatus Save(LoginPageContext page, Guid handle, bool dismiss) {
        lock (app.Gate) {
            var current = save;
            if (!page.HasTrustedInput || current?.Handle != handle
                || !current.Page.Matches(page, Scope(page, CredentialUse.OfferSave)) || !CanKeep(page, current))
                return LoginVaultStatus.StaleRevision;
            ClearSave();
            return dismiss ? LoginVaultStatus.Success : vault.Save(kind, current.Record, 0, submitted: true);
        }
    }

    private bool CanKeep(LoginPageContext page, SaveRequest candidate) =>
        candidate.Page.PageId == page.PageId && Scope(page, CredentialUse.OfferSave) is { } scope
        && candidate.Page.Scope.SameAssignment(scope) && candidate.Pending.SaveValidity(scope.Origin,
            app.Clock.Now.ToUnixTimeMilliseconds() / 1000d) == CredentialSaveValidity.Accepted;

    #endregion

    #region Actions - Scope

    internal bool HasSaveOffer(LoginPageContext page, Guid handle) {
        lock (app.Gate) {
            return save is { } candidate && candidate.Handle == handle
                && candidate.Page.DocumentId == page.Frame.Id && CanKeep(page, candidate);
        }
    }

    internal bool IsCurrent(LoginPageContext page) {
        lock (app.Gate) {
            if (save is { } candidate) return candidate.Page.Matches(page, Scope(page, CredentialUse.OfferSave)) && CanKeep(page, candidate);
            return fill is not { } choice || choice.Page.Matches(page, Scope(page, CredentialUse.Fill));
        }
    }

    protected virtual LoginPageScope? Scope(LoginPageContext page, CredentialUse use) =>
        page.WindowId == windowId ? LoginPageScope.Current(app, page, use) : null;

    #endregion

    #region Mutators

    internal void DismissFill() {
        lock (app.Gate) fill = null;
    }

    internal void Clear() {
        lock (app.Gate) {
            fill = null;
            ClearSave();
        }
    }

    private void Expire(Guid id) {
        lock (app.Gate) {
            if (save is { } candidate && kind.Id(candidate.Record) == id) ClearSave();
        }
    }

    private void ClearSave() {
        save = null;
        saveExpiry?.Dispose();
        saveExpiry = null;
    }

    #endregion

    #region Types

    private sealed record Assignment(LoginPageScope Scope, Guid PageId, string DocumentId) {
        #region Actions - Scope

        internal bool Matches(LoginPageContext page, LoginPageScope? current) =>
            current is not null && PageId == page.PageId && DocumentId == page.Frame.Id && Scope.SameAssignment(current);

        #endregion
    }

    protected sealed record FillChoice(AutofillChoice Shown, Guid Id, long Revision);
    private sealed record FillRequest(Assignment Page, LoginFormTarget Form, IReadOnlyList<FormField> Fields, int Focused,
        IReadOnlyList<FillChoice> Choices);
    private sealed record SaveRequest(Assignment Page, TRecord Record, CredentialPendingCandidate Pending, Guid Handle);

    #endregion
}
