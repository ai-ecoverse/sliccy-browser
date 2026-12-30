using System.Text;
using System.Text.Json;

using CrestCore.Contracts;

namespace CrestCore.Application;

/// A tab's back and forward history as its file keeps it across a relaunch:
/// the history as `PageHistory.Archive` writes it, and what the engine of the
/// entry it shows handed back, when it did, which also restores where the page
/// was scrolled to. A file this build cannot read holds nothing.
internal sealed record StoredTabHistory(PageHistory History, KeptTabPages.KeptState? State) {
    #region Static Variables

    /// The format this build writes and reads.
    private const int Version = 1;

    private const string VersionName = "version";
    private const string HistoryName = "history";
    private const string StateName = "state";
    private const string EngineName = "engine";
    private const string UrlName = "url";
    private const string BytesName = "bytes";

    #endregion

    #region Actions - Coding

    /// The file's contents, without the engine's state when they are over
    /// `TabHistoryFolder.MaximumBytes` with it. Null when they are over it
    /// anyway, or the history shows no entry yet.
    public byte[]? Encode() {
        if (History.Archive() is not { } archive) return null;
        // Bytes are stored as base64.
        var state = State is { } held && archive.Length + (held.State.State.Length + 2L) / 3 * 4 < TabHistoryFolder.MaximumBytes ? held : null;
        using var stream = new MemoryStream();
        using (var writer = new Utf8JsonWriter(stream)) {
            writer.WriteStartObject();
            writer.WriteNumber(VersionName, Version);
            writer.WritePropertyName(HistoryName);
            writer.WriteRawValue(archive, skipInputValidation: true);
            if (state is not null) {
                writer.WriteStartObject(StateName);
                writer.WriteString(EngineName, state.Engine.Name);
                writer.WriteString(UrlName, state.State.Url);
                writer.WriteBase64String(BytesName, state.State.State);
                writer.WriteEndObject();
            }
            writer.WriteEndObject();
        }
        return stream.Length <= TabHistoryFolder.MaximumBytes ? stream.ToArray() : null;
    }

    /// What `contents` keep, or null when this build cannot read them.
    public static StoredTabHistory? Decode(byte[]? contents) {
        if (contents is null) return null;
        try {
            using var document = JsonDocument.Parse(contents, JsonDepth.Preferences.Options);
            var root = document.RootElement;
            if (root.GetProperty(VersionName).GetInt32() != Version
                || PageHistory.Unarchive(Encoding.UTF8.GetBytes(root.GetProperty(HistoryName).GetRawText())) is not { } history) return null;
            return new(history, root.TryGetProperty(StateName, out var state) ? DecodeState(state) : null);
        } catch (Exception error) when (error is JsonException or InvalidOperationException or KeyNotFoundException or FormatException) {
            return null;
        }
    }

    private static KeptTabPages.KeptState? DecodeState(JsonElement state) =>
        EngineKind.Named(state.GetProperty(EngineName).GetString()) is { } engine && state.GetProperty(UrlName).GetString() is { } url
            ? new(engine, new PageRestoreState(url, state.GetProperty(BytesName).GetBytesFromBase64())) : null;

    #endregion
}
