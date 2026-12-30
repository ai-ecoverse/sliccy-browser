using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Tests;

/// The downloads an engine reports to the core.
internal static class DownloadFixtures {
    #region Actions - Reporting

    internal static Guid ProfileOf(CrestApp app, Guid workspace, Guid space) =>
        app.Workspace(workspace).Current.Spaces.First(candidate => candidate.Id == space).ProfileId;

    internal static EngineDownload Transfer(Guid profile, Guid? page, EngineDownloadState state = EngineDownloadState.Preparing,
        long received = 0, long total = 100, EngineDownloadWarning? warning = null, string token = "",
        EngineDownloadInterruption? interruption = null, string? detail = null) =>
        new("7", profile, page, "report.pdf", Path: null, received, total, new DateTimeOffset(2026, 9, 25, 0, 0, 0, TimeSpan.Zero),
            Restored: false, Paused: false, state, warning, interruption, detail, token);

    /// The engine asking where `download`'s file goes, with the platform's
    /// facts about a file named `name` that it declares as `mime`.
    internal static EngineDownloadDestinationRequested Destination(Guid prompt, EngineDownload download, string name,
        string? mime = null, bool userInitiated = true) =>
        new(prompt, download, name, ForcesPrompt: false,
            new DownloadRiskFacts(name, name, mime, ExtensionRunsCode: false, MimeTypeRunsCode: false, TypesRelated: null),
            userInitiated, SourceHost: "files.example");

    #endregion
}
