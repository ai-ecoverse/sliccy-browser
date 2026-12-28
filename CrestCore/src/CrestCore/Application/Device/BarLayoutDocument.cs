using System.Text.Json;
using System.Text.Json.Nodes;

using CrestCore.Contracts;

namespace CrestCore.Application;

/// This device's bar as the device store keeps it: one JSON document that
/// names the edge it stands on and every piece by its name. One the person
/// left as Crest's own holds its revision alone.
///
/// A document of a later shape is read no further than its schema and
/// revision, as read-only, and never written over. One that breaks this shape
/// anywhere is damaged: it reads as no bar, and the next change replaces it.
/// A piece this build does not know is not drawn, and its name keeps its
/// place in the document until the bar is reset. So does any member a later
/// build added, a reset or not.
internal static class BarLayoutDocument {
    #region Types

    /// A stored document as this build reads it: its tree, and the bar it
    /// holds.
    private sealed record Stored(JsonObject Document, BarLayout Layout);

    #endregion

    #region Static Variables

    private const int CurrentSchema = 1;

    private const string SchemaKey = "schema";
    private const string RevisionKey = "revision";
    private const string CustomizedKey = "customized";
    private const string EdgeKey = "edge";
    private const string RowKey = "row";
    private const string LeadKey = "lead";
    private const string TrailKey = "trail";
    private const string ColumnKey = "column";
    private const string ColumnStartsKey = "columnStarts";

    #endregion

    #region Actions - Reading

    /// The bar `document` holds, or null when there is none or it is damaged.
    public static BarLayout? Read(string? document) => Decode(document)?.Layout;

    /// `document` read once, or null when there is none or it is damaged.
    private static Stored? Decode(string? document) {
        if (document is null) return null;
        try {
            if (JsonNode.Parse(document, documentOptions: JsonDepth.Session.Options) is not JsonObject value
                || Integer(value[SchemaKey]) is not (>= 1 and var schema)) return null;
            var revision = Integer(value[RevisionKey]) is >= 0 and <= DeviceLayout.MaximumRevision and var read ? read : (long?)null;
            if (schema > CurrentSchema) return new(value, BarLayout.Untouched(revision ?? 0) with { IsReadOnly = true });
            if (revision is not { } kept || Boolean(value[CustomizedKey]) is not { } isCustomized) return null;
            if (!isCustomized) return new(value, BarLayout.Untouched(kept));
            if (Names(value[RowKey]) is not { } row || Names(value[ColumnKey]) is not { } column) return null;
            var starts = Names(value[ColumnStartsKey]);
            if (starts is null && value[ColumnStartsKey] is not null) return null;
            var layout = new BarLayout(BarEdge.Named(Text(value[EdgeKey])) ?? BarEdge.Bottom, Known(row), BarPiece.Named(Text(value[LeadKey])),
                BarPiece.Named(Text(value[TrailKey])), Known(column), IsCustomized: true, IsReadOnly: false, kept,
                starts is null ? null : Known(starts));
            return new(value, layout.Settled());
        } catch (Exception error) when (error is JsonException or ArgumentException or InvalidOperationException or FormatException) {
            return null;
        }
    }

    /// The names a stored list of pieces holds, or null where it is not one.
    private static List<string>? Names(JsonNode? node) =>
        node is JsonArray array && array.Select(Text).OfType<string>().ToList() is var names && names.Count == array.Count ? names : null;

    /// The pieces of `names` this build knows.
    private static List<BarPiece> Known(IEnumerable<string> names) => [.. names.Select(BarPiece.Named).OfType<BarPiece>()];

    #endregion

    #region Actions - Writing

    /// `layout` as its one document, over `kept`, the document the store
    /// holds now, or `kept` itself when a later build wrote it.
    public static string Write(BarLayout layout, string? kept) {
        ArgumentNullException.ThrowIfNull(layout);
        var stored = Decode(kept);
        if (kept is not null && stored is { Layout.IsReadOnly: true }) return kept;
        var document = stored?.Document ?? [];
        document[SchemaKey] = CurrentSchema;
        document[RevisionKey] = layout.Revision;
        document[CustomizedKey] = layout.IsCustomized;
        if (!layout.IsCustomized) {
            foreach (var key in new[] { EdgeKey, RowKey, LeadKey, TrailKey, ColumnKey, ColumnStartsKey }) document.Remove(key);
            return document.ToJsonString();
        }
        document[EdgeKey] = layout.Edge.Name;
        document[RowKey] = Listing(layout.Row, document[RowKey]);
        WriteEnd(document, LeadKey, layout.Lead);
        WriteEnd(document, TrailKey, layout.Trail);
        document[ColumnKey] = Listing(layout.Column, document[ColumnKey]);
        if (layout.ColumnStarts is { } starts) document[ColumnStartsKey] = Listing(starts, document[ColumnStartsKey]);
        else document.Remove(ColumnStartsKey);
        return document.ToJsonString();
    }

    /// `pieces` by name, with each name of the stored list `kept` this build
    /// does not know after the last piece before it there that the list still
    /// holds.
    private static JsonArray Listing(IReadOnlyList<BarPiece> pieces, JsonNode? kept) {
        List<string> names = [.. pieces.Select(piece => piece.Name)];
        var before = Names(kept) ?? [];
        foreach (var (index, name) in before.Index()) {
            if (BarPiece.Named(name) is not null || names.Contains(name)) continue;
            var followed = before.Take(index).LastOrDefault(names.Contains);
            names.Insert(followed is null ? 0 : names.IndexOf(followed) + 1, name);
        }
        return new([.. names.Select(name => (JsonNode)JsonValue.Create(name)!)]);
    }

    /// Writes the piece at an end of the address under `key`. One this build
    /// does not know stays there until the person puts another in its place.
    private static void WriteEnd(JsonObject document, string key, BarPiece? piece) {
        if (piece is not null) document[key] = piece.Name;
        else if (BarPiece.Named(Text(document[key])) is not null) document.Remove(key);
    }

    #endregion

    #region Actions - Support

    private static bool? Boolean(JsonNode? node) => node is JsonValue value && value.TryGetValue(out bool on) ? on : null;

    private static string? Text(JsonNode? node) => node is JsonValue value && value.TryGetValue(out string? text) ? text : null;

    private static long? Integer(JsonNode? node) => node is JsonValue value && value.TryGetValue(out long number) ? number : null;

    #endregion
}
