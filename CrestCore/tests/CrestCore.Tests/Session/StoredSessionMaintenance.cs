using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Tests.Session;

/// Session repair and sync materialization over the stored session's JSON,
/// as the tests' fixtures hold sessions.
internal static class StoredSessionMaintenance {
    #region Actions - Session maintenance

    /// `source` repaired, as stored JSON, with where each of its tabs' native
    /// assets come from.
    internal static JsonObject Repair(JsonObject source, double now, IIdSource ids, out IReadOnlyList<NativeSessionMaintenance.TabOrigin> origins) =>
        StoredSessionCodec.Encode(NativeSessionMaintenance.Repair(StoredSessionCodec.DecodeSession(source), StoredSessionCodec.Date(now),
            emptySpace: null, ids, out origins));

    /// `source` repaired, as stored JSON.
    internal static JsonObject Repair(JsonObject source, double now, IIdSource? ids = null) =>
        Repair(source, now, ids ?? new SystemIdSource(), out _);

    /// `session` with the shared `records` applied, as stored JSON.
    internal static JsonObject Materialize(JsonObject session, JsonNode preferences, IReadOnlyList<JsonObject> records, double now,
        SpaceAccessAuthority? access = null) => StoredSessionCodec.Encode(NativeSyncMaterializer.Materialize(
            StoredSessionCodec.DecodeSession(session), NativeSyncProjection.Preferences(preferences),
            records.Select(SyncSessionRecord.Read).ToArray(), StoredSessionCodec.Date(now), access));

    #endregion
}
