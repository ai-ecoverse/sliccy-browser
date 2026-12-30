import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

const [closing, front, showing] = ["window-closing", "window-front", "window-showing"];

let server;
let WindowClosing;
let PagePhase;
let ShellCloseReason;
let locks;

before(async () => {
    locks = Object.getOwnPropertyDescriptor(navigator, "locks");
    Object.defineProperty(navigator, "locks", {
        configurable: true,
        value: { request: (_name, work) => work() },
    });
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ WindowClosing } = await server.ssrLoadModule("/src/WindowClosing.ts"));
    ({ PagePhase } = await server.ssrLoadModule("@crest/contracts"));
    ({ ShellCloseReason } = await server.ssrLoadModule("@crest/core-client"));
});

after(async () => {
    if (locks) Object.defineProperty(navigator, "locks", locks);
    else delete navigator.locks;
    await server?.close();
});

/** Closes a window whose page is of `space`, beside a front window over "work" and one behind it that shows `tab-1`. */
async function closeWindow({ takes }) {
    const steps = [];
    const page = {
        id: "page-1",
        tabId: "tab-1",
        spaceId: "home",
        workspaceId: "mine",
        windowId: closing,
        phase: PagePhase.live,
    };
    const shown = { ...page, id: "page-2", tabId: "tab-2", spaceId: "work", windowId: front };
    const pages = new Map([
        [page.id, page],
        [shown.id, shown],
    ]);
    const window = (id, spaceId, tabId) => [
        id,
        { id, workspaceId: "mine", shownSpaceId: spaceId, shownTabs: [{ spaceId, tabId }], splits: [] },
    ];
    const space = (id) => [id, { id, profileId: id, settings: {}, tabs: [], splits: [] }];
    const state = {
        pages,
        windows: new Map([window(front, "work", "tab-2")]),
        workspaces: new Map([["mine", { spaces: new Map([space("home"), space("work")]) }]]),
        subscribe: () => () => undefined,
    };
    const core = {
        state,
        query: async () => false,
        send: async (intent) => {
            if ("keepsState" in intent) steps.push("release");
            else if ("windowId" in intent) steps.push("closed");
        },
        request: async ({ pageId, windowId }) => {
            steps.push(`${pageId} in use in ${windowId}`);
            return true;
        },
        handoffPage: async (_shell, _page, _source, destination) => {
            steps.push(`to ${destination}`);
            if (!takes.includes(destination)) throw new Error("refused");
            pages.set(page.id, { ...page, windowId: destination });
        },
    };
    const closed = Promise.withResolvers();
    const shell = { close: async () => closed.resolve() };
    const session = {
        core,
        state,
        shell,
        windowId: closing,
        workspaceId: "mine",
        closing: { current: false },
        setup: { current: false },
    };
    new WindowClosing(session, shell).throughCore();
    shell.onCloseRequested(false, [closing, front, showing], [page.id], ShellCloseReason.quit);
    await closed.promise;
    return steps;
}

test("a closing window's page goes on in a window left, once the core knows the window closed", async () => {
    assert.deepEqual(await closeWindow({ takes: [front] }), ["closed", `to ${front}`, `page-2 in use in ${front}`]);
});

test("a page no window left can take goes for good", async () => {
    assert.deepEqual(await closeWindow({ takes: [] }), ["closed", `to ${front}`, `to ${showing}`, "release"]);
});
