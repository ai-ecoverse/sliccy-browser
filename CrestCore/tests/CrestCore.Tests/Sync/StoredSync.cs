using CrestCore.Application;

namespace CrestCore.Tests;

/// A core that keeps a session and its journal in a file, with the workspace,
/// the session and the sync component it opened from there.
internal sealed record StoredSync(CrestApp App, Guid Workspace, NativeSessionAuthority Session, NativeSyncAuthority Sync)
    : IDisposable {
    public void Dispose() => App.Dispose();
}
