using System.Text.Json.Nodes;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A session whose first Space holds, in order, a pinned tab, a saved tab
/// in a saved folder, three open tabs of which the last two are a split,
/// an open tab, and an open tab in an open folder; its second Space holds
/// one open tab.
internal sealed class BatchSpace {
    public Guid Space { get; } = Guid.NewGuid();
    public Guid Other { get; } = Guid.NewGuid();
    public Guid Pinned { get; } = Guid.NewGuid();
    public Guid Saved { get; } = Guid.NewGuid();
    public Guid Open { get; } = Guid.NewGuid();
    public Guid Left { get; } = Guid.NewGuid();
    public Guid Right { get; } = Guid.NewGuid();
    public Guid Last { get; } = Guid.NewGuid();
    public Guid Filed { get; } = Guid.NewGuid();
    public Guid Resident { get; } = Guid.NewGuid();
    public Guid SavedFolder { get; } = Guid.NewGuid();
    public Guid OpenFolder { get; } = Guid.NewGuid();
    public Guid Split { get; } = Guid.NewGuid();
    public JsonNode Session { get; }

    public BatchSpace() {
        var fixture = SavedSession();
        Session = fixture.Document["session"]!;
        Session.AsObject().Remove("disposableSeedMarker");
        var space = Session["spaces"]![0]!.AsObject();
        space["id"] = SwiftId(Space);
        space["tabs"] = new JsonArray(Tab(Pinned, "pinned"), Tab(Saved, "saved", SavedFolder), Tab(Open, "current"),
            Tab(Left, "current", split: Split), Tab(Right, "current", split: Split), Tab(Last, "current"),
            Tab(Filed, "current", OpenFolder));
        space["folders"] = new JsonArray(Folder(SavedFolder, "saved"), Folder(OpenFolder, "current"));
        space["splitGroups"] = new JsonArray(new JsonObject { ["id"] = Split.ToString(), ["customTitle"] = "Research" });
        space.Remove("selectedTabID");
        var other = space.DeepClone().AsObject();
        other["id"] = SwiftId(Other);
        other["profile"] = new JsonObject { ["id"] = Guid.NewGuid().ToString() };
        other["tabs"] = new JsonArray(Tab(Resident, "current"));
        other["folders"] = new JsonArray();
        other["splitGroups"] = new JsonArray();
        other["history"] = new JsonArray();
        Session["spaces"]!.AsArray().Add(other);
        Session.AsObject().Remove("selectedSpaceID");
    }

    /// Gives the open folder a collapsed folder of its own, after the open
    /// folder's tab, that holds a named, collapsed split of two tabs, and
    /// answers them.
    public (Guid Folder, Guid Split, Guid Left, Guid Right) Nest() {
        var (folder, split, left, right) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var space = Session["spaces"]![0]!;
        space["tabs"]!.AsArray().Add(Tab(left, "current", folder, split));
        space["tabs"]!.AsArray().Add(Tab(right, "current", folder, split));
        var inner = Folder(folder, "current");
        inner["title"] = "Inner";
        inner["parentID"] = SwiftId(OpenFolder);
        inner["isCollapsed"] = true;
        space["folders"]!.AsArray().Add(inner);
        space["splitGroups"]!.AsArray().Add(new JsonObject { ["id"] = split.ToString(), ["customTitle"] = "Reading", ["isCollapsed"] = true });
        return (folder, split, left, right);
    }

    private static JsonObject Tab(Guid id, string placement, Guid? folder = null, Guid? split = null) => new() {
        ["id"] = SwiftId(id),
        ["title"] = "Page",
        ["url"] = $"https://batch.example/{id}",
        ["placement"] = placement,
        ["savedURL"] = placement == "current" ? null : $"https://batch.example/{id}",
        ["folderID"] = folder is { } folderId ? SwiftId(folderId) : null,
        ["splitGroupID"] = split is { } group ? SwiftId(group) : null,
        ["symbol"] = "globe",
        ["lastActivatedAt"] = 800000000.0
    };

    private static JsonObject Folder(Guid id, string location) => new() {
        ["id"] = SwiftId(id),
        ["title"] = "Folder",
        ["location"] = location
    };
}
