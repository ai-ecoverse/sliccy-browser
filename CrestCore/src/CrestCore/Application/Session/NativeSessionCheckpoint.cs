using System.Buffers;
using System.Collections.Concurrent;
using System.Text.Json;
using System.Text.Json.Nodes;

using CrestCore.Contracts;

namespace CrestCore.Application;

/// An immutable, encodable revision of the session: the `core` part holds the
/// Spaces and their records without history, and each Space's history is its
/// own part, named by the Space's identity. Selection is window state, so no
/// part carries it. Storage writes these bytes; tests read them to see the
/// stored format.
internal sealed class NativeSessionCheckpoint {
    #region Static Variables

    internal const string CorePart = "core";

    #endregion

    #region Variables

    private readonly SessionState session;
    private readonly ConcurrentDictionary<string, byte[]> parts = new();

    #endregion

    #region Constructors

    internal NativeSessionCheckpoint(SessionState session) => this.session = session;

    #endregion

    #region Actions - Checkpoint

    /// The part named `core`, or a Space's history named by its identity.
    public byte[] Read(string part) => parts.GetOrAdd(part, Encode);

    /// The session without history.
    internal byte[] Core() => Read(CorePart);

    /// One Space's history.
    internal byte[] History(Guid spaceId) => Read(spaceId.ToString());

    private byte[] Encode(string part) {
        if (part != CorePart) {
            var spaceId = Guid.Parse(part);
            return StoredSessionCodec.EncodeHistoryUtf8(session.Spaces.Single(space => space.Id == spaceId).History);
        }
        JsonNode value = StoredSessionCodec.EncodeStored(
            session with { Spaces = session.Spaces.Select(space => space with { History = [] }).ToArray() });
        var buffer = new ArrayBufferWriter<byte>(4096);
        using (var writer = new Utf8JsonWriter(buffer)) value.WriteTo(writer);
        return buffer.WrittenSpan.ToArray();
    }

    #endregion
}
