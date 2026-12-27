using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Tests;

/// The sign-in form of a page, and the login a test keeps for it.
internal static class LoginFixtures {
    #region Static Variables

    internal static readonly CredentialOrigin VaultLoginOrigin = new("https", "login.example", 443);

    internal static readonly LoginFormTarget VaultLoginTarget = new("form-1", 1);

    internal static readonly FormField VaultUsername = new(0, FormInputType.Text, "username", "", "", "", "",
        true, true, true, null, null, null, "", []);

    internal static readonly FormField VaultPassword = new(1, FormInputType.Password, "current-password", "", "", "", "",
        true, true, true, null, null, null, "", []);

    #endregion

    #region Actions - The form

    internal static CredentialFormFacts LoginFacts(CredentialCaptureEvent kind) =>
        new(kind, VaultLoginOrigin, VaultLoginOrigin, true, true, [VaultUsername, VaultPassword], 1,
            new(SubmitTrigger.FormSubmit, true, ""), false, false, true, true);

    internal static LoginVaultStatus MustNotDeliver(LoginPageContext page, LoginFormTarget form, LoginFillFields fields,
        string username, ReadOnlySpan<byte> password, LoginVaultRevision? _) => throw new InvalidOperationException("No value should be delivered.");

    #endregion
}
