import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

const workspaceId = "workspace";
const folderId = "folder";

let server;
let contracts;
let CoreState;
let state;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    contracts = await server.ssrLoadModule("@crest/contracts");
    ({ CoreState } = await server.ssrLoadModule("@crest/core-client"));
});

after(async () => {
    await server?.close();
});

const list = (section, folder, ...ids) => ({
    section,
    folderId: folder,
    rows: ids.map((id) => ({
        id,
        kind: id === folderId ? contracts.SidebarRowKind.folder : contracts.SidebarRowKind.tab,
        parentFolderId: folder,
        depth: folder ? 1 : 0,
        members: id === folderId ? [] : [id],
    })),
    tabCount: ids.length,
});
const space = (id, membership = null) => ({
    id,
    membership,
    folders: [],
    tabs: [],
    history: [],
    sidebar: { lists: [] },
});

beforeEach(() => {
    const { saved, current } = contracts.TabPlacement;
    const first = {
        ...space("A"),
        sidebar: { lists: [list(saved, null, folderId), list(current, null), list(saved, folderId, "one")] },
    };
    state = new CoreState();
    state.apply([
        contracts.WorkspaceOpened({
            workspaceId,
            kind: contracts.WorkspaceKind.persistent,
            session: {
                spaces: [first, space("B"), space("C")],
                defaultSpaceId: "A",
                disposableSeedMarker: null,
                spaceDeletions: [],
                spaceGroups: [],
                appPreferences: null,
            },
        }),
    ]);
});

/** Delivers `change` twice, since every change is idempotent, and checks what the reader holds each time. */
const deliver = (change, check) => {
    for (const delivery of ["first delivery", "repeat"]) {
        state.apply([change]);
        check(delivery);
    }
};

test("a folder keeps one inside as it moves between sections, so a later edit is the one shown", () => {
    const { saved, current } = contracts.TabPlacement;
    // The order of the lists says nothing; each names its section or folder.
    const sorted = (lists) =>
        lists.toSorted((a, b) => (a.folderId ?? a.section.name).localeCompare(b.folderId ?? b.section.name));
    const shows = (expected, lists, removedFolderIds = []) =>
        deliver(contracts.SidebarChanged({ workspaceId, spaceId: "A", lists, removedFolderIds }), (delivery) =>
            assert.deepEqual(sorted(state.space(workspaceId, "A").sidebar.lists), sorted(expected), delivery),
        );

    const savedRoots = [list(saved, null, folderId), list(current, null)];
    const opened = [list(saved, null), list(current, null, folderId), list(current, folderId, "one")];
    shows(opened, opened);

    const returned = [...savedRoots, list(saved, folderId, "one")];
    shows(returned, returned);

    const edited = list(saved, folderId, "one", "two");
    shows([...savedRoots, edited], [edited]);

    const emptied = [list(saved, null), list(current, null)];
    shows(emptied, emptied, [folderId]);
});

test("a Space that arrives again whole goes after the Spaces that stay, unless the core names the order", () => {
    const holds = (expected, added, removed, order = null) =>
        deliver(contracts.SpacesChanged({ workspaceId, added, removed, order }), (delivery) => {
            const workspace = state.workspaces.get(workspaceId);
            assert.deepEqual(workspace.order, expected, delivery);
            assert.deepEqual([...workspace.spaces.keys()].toSorted(), expected.toSorted(), delivery);
            for (const arrived of added) assert.equal(workspace.spaces.get(arrived.id), arrived, delivery);
        });

    const joined = space("B", { primaryId: "C", sharedProfileId: null, modifiedAt: new Date(0) });
    holds(["A", "C", "B", "D"], [joined, space("D")], ["B"]);
    holds(["B", "A", "C", "D"], [space("B")], ["B"], ["B", "A", "C", "D"]);
    holds(["B", "C", "D"], [], ["A"]);
});

test("a Space's records follow each change's own placement, and an order when the change names one", () => {
    const record = (id, title = id) => ({ id, title });
    const holds = (field, change, expected, values) =>
        deliver(change({ workspaceId, spaceId: "A", removed: [], order: null, ...values }), (delivery) =>
            assert.deepEqual(state.space(workspaceId, "A")[field], expected, delivery),
        );
    const [one, two, three, four] = ["1", "2", "3", "4"].map((id) => record(id));

    // An updated tab keeps its place and a new one goes last.
    const { TabsChanged, HistoryChanged } = contracts;
    const renamed = record("1", "renamed");
    holds("tabs", TabsChanged, [one, two, three], { updated: [one, two, three] });
    holds("tabs", TabsChanged, [renamed, three, four], { updated: [renamed, four], removed: ["2"] });
    holds("tabs", TabsChanged, [two, four, renamed, three], { updated: [two], order: ["2", "4", "1", "3"] });

    // Visits go first in their own order, a revisited entry with them.
    const revisited = record("1", "revisited");
    const retitled = record("4", "retitled");
    holds("history", HistoryChanged, [one, two, three], { recorded: [one, two, three] });
    holds("history", HistoryChanged, [four, revisited, two], { recorded: [four, revisited], removed: ["3"] });
    holds("history", HistoryChanged, [revisited, retitled, two], { recorded: [retitled], order: ["1", "4", "2"] });
    holds("history", HistoryChanged, [revisited, record("4", "again"), two], {
        recorded: [record("4", "again")],
        order: ["1", "4", "2"],
    });
});
