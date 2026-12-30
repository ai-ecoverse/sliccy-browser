using System.Text.Json.Nodes;

using CrestCore.Contracts;

using Key = CrestCore.Application.BrowserDataFile.Key;

namespace CrestCore.Application;

/// A tab in a Space's archive as a Crest browser-data file keeps it, with the
/// reason it arrived there spelled as the reason's name.
internal sealed record BrowserDataArchivedTab(BrowserDataTab Tab, DateTimeOffset ArchivedAt, ArchiveReason Reason) {
    #region Actions - Reading

    public static BrowserDataArchivedTab Read(BrowserDataValue value) => new(BrowserDataTab.Read(value.Nested(Key.Tab)),
        value.Date(Key.ArchivedAt), ArchiveReason.Named(value.Text(Key.Reason)) ?? throw BrowserDataValue.Invalid());

    /// The archived tab a Space keeps, with a new identity. Throws
    /// `ArchiveInvalid` for a tab a Space would not keep, or one saved or
    /// pinned, which the archive never holds.
    public ArchivedTabState Materialize(Guid id) {
        var tab = Tab.Materialize(id, new Dictionary<Guid, Guid>(), new Dictionary<Guid, Guid>());
        if (tab.Placement.IsDurable) throw BrowserDataValue.Invalid();
        return new(tab, ArchivedAt, Reason);
    }

    #endregion

    #region Actions - Writing

    public static BrowserDataArchivedTab From(ArchivedTabState archived) {
        ArgumentNullException.ThrowIfNull(archived);
        return new(BrowserDataTab.From(archived.Tab), archived.ArchivedAt, archived.Reason);
    }

    public JsonObject Write() => new() {
        [Key.Tab] = Tab.Write(),
        [Key.ArchivedAt] = ImportDate.UnixMilliseconds(ArchivedAt),
        [Key.Reason] = Reason.Name
    };

    #endregion
}
