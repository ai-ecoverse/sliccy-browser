using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using static CrestCore.Tests.PageFixtures;
using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

internal sealed class LoginPageTestHost : IDisposable {
    #region Variables

    internal CrestApp App { get; }
    internal LoginVaultProfile Profile { get; } = new();
    internal Guid Workspace { get; }
    internal Guid Window { get; } = Guid.NewGuid();
    internal Guid Space { get; }
    internal Guid OtherSpace { get; }
    internal LoginPageSession Session { get; }
    internal TestClock Clock { get; } = new(new DateTimeOffset(2026, 11, 30, 12, 0, 0, TimeSpan.Zero));
    private readonly Engine engine;

    #endregion

    #region Constructors

    internal LoginPageTestHost(WorkspaceKind kind) {
        App = new CrestApp(new AppConfiguration(null, DevicePlatform.Windows), Clock, new TestIds());
        engine = App.RegisterEngine(new EngineRegistration(EngineKind.Chromium, EngineCapability.Required, IsDefault: true),
            new RecordingEngine().Run);
        Workspace = kind.IsPrivate ? TestWorkspaces.Opened(App.Send(new OpenWorkspace(kind, Seed: null)))
            : TestWorkspaces.Open(App, TwoSpaceSession(), kind);
        var spaces = App.Workspace(Workspace).Current.Spaces;
        Space = spaces[0].Id;
        OtherSpace = spaces.Count > 1 ? spaces[1].Id : Guid.Empty;
        foreach (var space in spaces) {
            var enabled = space.Settings.CredentialPreferences with { IsEnabled = true };
            App.Send(new SetCredentialPreferences(Workspace, space.Id, enabled));
        }
        App.Send(new OpenWindow(Window, Workspace, false, null, Space, [], RestoresTabs: true));
        Session = new(App, Profile.Vault, Window);
    }

    #endregion

    #region Actions - Pages

    internal LoginPageContext OpenPage(Guid space, CredentialOrigin origin) {
        App.Send(new ShowSpace(Window, space));
        var (_, pageId) = ShowNewTab(App, engine, Clock, Workspace, Window, space, origin.Spelling);
        return Navigate(new(Window, pageId, new("", true, "", "", 0, false, 0, 0), IsForeground: true,
            HasPrivateCredentialChannel: true, PasswordsHandledElsewhere: false, HasTrustedInput: true,
            new HashSet<SpaceAccessAssignment>()), origin, "first-document");
    }

    internal LoginPageContext Navigate(LoginPageContext context, CredentialOrigin origin, string documentId) {
        App.Report(engine, new NavigationCommitted(context.PageId, origin.Spelling, SameDocument: false));
        App.Report(engine, new PageStateChanged(context.PageId, Showing(origin.Spelling) with {
            Security = PageSecurityFacts.Unknown with { CryptographicScheme = true, ConnectionJudged = true }
        }));
        return context with { Frame = new(documentId, true, origin.Scheme, origin.Host, origin.Port, false, 0, 0) };
    }

    public void Dispose() {
        Session.Dispose();
        App.Dispose();
        Profile.Dispose();
    }

    #endregion
}
