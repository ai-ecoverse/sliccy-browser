using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Crest's own browser-data file, which an export writes and an import reads
/// back: a JSON document naming its format and schema version, with each
/// Space as `BrowserDataSpace` keeps it and times in milliseconds since 1970.
/// Its keys are written sorted and indented, and reading accepts every schema
/// version since the first.
internal static class BrowserDataFile {
    #region Types

    /// The names of the file's members, in every record it holds. The format is
    /// versioned on its own, so they never follow the stored session's.
    internal static class Key {
        public const string Accent = "accent";
        public const string Alpha = "alpha";
        public const string ArchivedAt = "archivedAt";
        public const string ArchivedTabs = "archivedTabs";
        public const string Blue = "blue";
        public const string Branding = "branding";
        public const string BrowsingPreferences = "browsingPreferences";
        public const string CollapseModifiedAt = "collapseModifiedAt";
        public const string Color = "color";
        public const string CompactModifiedAt = "compactModifiedAt";
        public const string CustomIconSymbol = "customIconSymbol";
        public const string CustomTitle = "customTitle";
        public const string ExportedAt = "exportedAt";
        public const string FirstVisitedAt = "firstVisitedAt";
        public const string FolderId = "folderID";
        public const string Folders = "folders";
        public const string Format = "format";
        public const string Green = "green";
        public const string History = "history";
        public const string IconCollapseModifiedAt = "iconCollapseModifiedAt";
        public const string IconModifiedAt = "iconModifiedAt";
        public const string Id = "id";
        public const string IsCollapsed = "isCollapsed";
        public const string IsCollapsedToIcons = "isCollapsedToIcons";
        public const string IsCompact = "isCompact";
        public const string IsGroup = "isGroup";
        public const string Kind = "kind";
        public const string LastActivatedAt = "lastActivatedAt";
        public const string LastVisitedAt = "lastVisitedAt";
        public const string Location = "location";
        public const string Name = "name";
        public const string NativeContent = "nativeContent";
        public const string OrderAnchorTabId = "orderAnchorTabID";
        public const string ParentId = "parentID";
        public const string Placement = "placement";
        public const string Reason = "reason";
        public const string Red = "red";
        public const string ResourceId = "resourceID";
        public const string SavedUrl = "savedURL";
        public const string SchemaVersion = "schemaVersion";
        public const string SelectedTabId = "selectedTabID";
        public const string Spaces = "spaces";
        public const string SplitGroupId = "splitGroupID";
        public const string SplitGroups = "splitGroups";
        public const string Symbol = "symbol";
        public const string Tab = "tab";
        public const string Tabs = "tabs";
        public const string Tint = "tint";
        public const string TintModifiedAt = "tintModifiedAt";
        public const string Title = "title";
        public const string TitleModifiedAt = "titleModifiedAt";
        public const string Url = "url";
        public const string VisitCount = "visitCount";
    }

    #endregion

    #region Static Variables

    public const string Format = "com.pauldavis.crest.browser-data";
    public const int SchemaVersion = 5;
    /// The largest file an import reads or an export writes, in megabytes and
    /// in bytes.
    public const int MaximumMegabytes = 50;
    public const int MaximumBytes = MaximumMegabytes * 1024 * 1024;

    private static readonly JsonDocumentOptions Document = JsonDepth.Session.Options;
    private static readonly JsonWriterOptions Writer = new() {
        Indented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        SkipValidation = false
    };

    #endregion

    #region Actions - Reading

    /// The Spaces `contents` holds, as a file keeps them. Throws `Rejected`
    /// with `ArchiveTooLarge`, `NotAnArchive`, `UnsupportedArchiveVersion` or
    /// `ArchiveInvalid`.
    public static IReadOnlyList<BrowserDataSpace> Read(ReadOnlySpan<byte> contents) {
        if (contents.Length > MaximumBytes) throw new Rejected(new ArchiveTooLarge());
        JsonNode? root;
        try {
            root = JsonNode.Parse(contents, documentOptions: Document);
        } catch (JsonException) {
            throw BrowserDataValue.Invalid();
        }
        BrowserDataValue file;
        string format;
        int version;
        IReadOnlyList<BrowserDataSpace> spaces;
        try {
            file = BrowserDataValue.Of(root);
            format = file.Text(Key.Format);
            version = file.Integer(Key.SchemaVersion);
            _ = file.Date(Key.ExportedAt);
            spaces = [.. file.Items(Key.Spaces).Select(BrowserDataSpace.Read)];
        } catch (Exception error) when (error is InvalidOperationException or FormatException or BrowserRuleException) {
            throw BrowserDataValue.Invalid();
        }
        if (format != Format) throw new Rejected(new NotAnArchive());
        if (version is < 1 or > SchemaVersion) throw new Rejected(new UnsupportedArchiveVersion(version));
        if (spaces.Count is 0 or > SessionState.MaximumSpaces) throw BrowserDataValue.Invalid();
        return spaces;
    }

    #endregion

    #region Actions - Writing

    /// The file of `spaces`, exported at `exportedAt`. Throws `Rejected` with
    /// `ArchiveTooLarge` when it would be larger than an import reads.
    public static byte[] Write(IEnumerable<BrowserDataSpace> spaces, DateTimeOffset exportedAt) {
        var root = new JsonObject {
            [Key.Format] = Format,
            [Key.SchemaVersion] = SchemaVersion,
            [Key.ExportedAt] = ImportDate.UnixMilliseconds(exportedAt),
            [Key.Spaces] = new JsonArray([.. spaces.Select(space => (JsonNode)space.Write())])
        };
        var buffer = new MemoryStream();
        using (var writer = new Utf8JsonWriter(buffer, Writer)) WriteSorted(writer, root);
        return buffer.Length > MaximumBytes ? throw new Rejected(new ArchiveTooLarge()) : buffer.ToArray();
    }

    /// An identity as the file spells it.
    public static JsonNode Identity(Guid id) => JsonValue.Create(id.ToString("D").ToUpperInvariant());

    /// A color as the file spells it.
    public static JsonObject Color(BrandColor color) {
        ArgumentNullException.ThrowIfNull(color);
        return new() { [Key.Red] = color.Red, [Key.Green] = color.Green, [Key.Blue] = color.Blue, [Key.Alpha] = color.Alpha };
    }

    /// `node` with every object's keys in order, as the Apple platforms'
    /// encoder sorts them.
    private static void WriteSorted(Utf8JsonWriter writer, JsonNode? node) {
        switch (node) {
            case JsonObject value:
                writer.WriteStartObject();
                foreach (var member in value.OrderBy(member => member.Key, StringComparer.Ordinal)) {
                    writer.WritePropertyName(member.Key);
                    WriteSorted(writer, member.Value);
                }
                writer.WriteEndObject();
                break;
            case JsonArray items:
                writer.WriteStartArray();
                foreach (var item in items) WriteSorted(writer, item);
                writer.WriteEndArray();
                break;
            case null:
                writer.WriteNullValue();
                break;
            default:
                node.WriteTo(writer);
                break;
        }
    }

    #endregion
}
