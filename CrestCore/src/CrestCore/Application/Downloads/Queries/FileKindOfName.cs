using CrestCore.Application;

namespace CrestCore.Contracts;

/// What kind of file one named `Filename` is, for a picture of a download that
/// starts before the core records it. A recorded download's row carries its
/// own kind.
public sealed record FileKindOfName(string Filename) : Query<DownloadFileKind> {
    #region Actions - Answering

    internal override DownloadFileKind Answer(CrestApp app) => DownloadFileKind.ForFilename(Filename);

    #endregion
}
