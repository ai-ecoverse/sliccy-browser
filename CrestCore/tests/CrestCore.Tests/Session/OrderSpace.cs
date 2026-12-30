using System.Text.Json.Nodes;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A session whose first Space holds, in order: pinned tabs P1 and P2, a
/// saved tab S1 in the collapsed saved folder Kept, a saved tab S2, open tabs
/// C1, the split A B, the Start Page N, C2, C3 in the open folder Open, C4 in
/// the collapsed open folder Shut, and C5. Its sidebar shows, in order: P1,
/// P2, Kept, S2, C1, the split, C2, Open, C3, Shut, C5. Two more Spaces hold
/// one tab each. `extraPinned` more pinned tabs follow P2, and `extraMembers`
/// more tabs of the split follow B.
internal sealed class OrderSpace {
    public Guid Space { get; } = Guid.NewGuid();
    public Guid Second { get; } = Guid.NewGuid();
    public Guid Third { get; } = Guid.NewGuid();
    public Guid P1 { get; } = Guid.NewGuid();
    public Guid P2 { get; } = Guid.NewGuid();
    public Guid S1 { get; } = Guid.NewGuid();
    public Guid S2 { get; } = Guid.NewGuid();
    public Guid C1 { get; } = Guid.NewGuid();
    public Guid A { get; } = Guid.NewGuid();
    public Guid B { get; } = Guid.NewGuid();
    public Guid N { get; } = Guid.NewGuid();
    public Guid C2 { get; } = Guid.NewGuid();
    public Guid C3 { get; } = Guid.NewGuid();
    public Guid C4 { get; } = Guid.NewGuid();
    public Guid C5 { get; } = Guid.NewGuid();
    public Guid Kept { get; } = Guid.NewGuid();
    public Guid Open { get; } = Guid.NewGuid();
    public Guid Shut { get; } = Guid.NewGuid();
    public Guid Split { get; } = Guid.NewGuid();
    public Guid SecondTab { get; } = Guid.NewGuid();
    public Guid ThirdTab { get; } = Guid.NewGuid();
    public JsonNode Session { get; }

    /// The tab each stop shows, in order, while the saved section is expanded.
    public Guid[] Stops => [P1, P2, S2, C1, A, C2, C3, C5];

    public OrderSpace(bool savedExpanded = true, int extraPinned = 0, int extraMembers = 0) {
        Session = SavedSession().Document["session"]!;
        Session.AsObject().Remove("disposableSeedMarker");
        Session.AsObject().Remove("selectedSpaceID");
        var space = Session["spaces"]![0]!.AsObject();
        space["id"] = SwiftId(Space);
        space["isSavedTabsExpanded"] = savedExpanded;
        space["tabs"] = new JsonArray([Tab(P1, "pinned"), Tab(P2, "pinned"),
            .. Enumerable.Range(0, extraPinned).Select(_ => Tab(Guid.NewGuid(), "pinned")), Tab(S1, "saved", Kept), Tab(S2, "saved"),
            Tab(C1, "current"), Tab(A, "current", split: Split), Tab(B, "current", split: Split),
            .. Enumerable.Range(0, extraMembers).Select(_ => Tab(Guid.NewGuid(), "current", split: Split)),
            Tab(N, "current", startPage: true), Tab(C2, "current"), Tab(C3, "current", Open), Tab(C4, "current", Shut), Tab(C5, "current")]);
        space["folders"] = new JsonArray(Folder(Kept, "saved", collapsed: true), Folder(Open, "current", collapsed: false),
            Folder(Shut, "current", collapsed: true));
        space["splitGroups"] = new JsonArray();
        space.Remove("selectedTabID");
        Session["spaces"]!.AsArray().Add(Other(space, Second, SecondTab));
        Session["spaces"]!.AsArray().Add(Other(space, Third, ThirdTab));
    }

    private static JsonObject Other(JsonObject first, Guid id, Guid tab) {
        var other = first.DeepClone().AsObject();
        other["id"] = SwiftId(id);
        other["profile"] = new JsonObject { ["id"] = Guid.NewGuid().ToString() };
        other["tabs"] = new JsonArray(Tab(tab, "current"));
        other["folders"] = new JsonArray();
        other["history"] = new JsonArray();
        return other;
    }

    private static JsonObject Tab(Guid id, string placement, Guid? folder = null, Guid? split = null, bool startPage = false) => new() {
        ["id"] = SwiftId(id),
        ["title"] = "Page",
        ["url"] = startPage ? null : $"https://order.example/{id}",
        ["placement"] = placement,
        ["savedURL"] = placement == "current" || startPage ? null : $"https://order.example/{id}",
        ["folderID"] = folder is { } folderId ? SwiftId(folderId) : null,
        ["splitGroupID"] = split is { } group ? SwiftId(group) : null,
        ["symbol"] = "globe",
        ["lastActivatedAt"] = 800000000.0
    };

    private static JsonObject Folder(Guid id, string location, bool collapsed) => new() {
        ["id"] = SwiftId(id),
        ["title"] = "Folder",
        ["location"] = location,
        ["isCollapsed"] = collapsed
    };
}
