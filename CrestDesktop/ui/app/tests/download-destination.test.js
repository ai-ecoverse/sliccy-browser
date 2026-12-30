import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let WindowPrompts;
let Downloads;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ WindowPrompts } = await server.ssrLoadModule("/src/shell/prompts/WindowPrompts.svelte.ts"));
    ({ Downloads } = await server.ssrLoadModule("/src/Downloads.svelte.ts"));
});

after(() => server?.close());

/** A window whose queue lists the destination question `prompt-1` until its answer reaches the core. */
function asking(chooser) {
    const surface = { suggestedFilename: "notes.txt", asksWhereToSave: true };
    const question = { promptId: "prompt-1", surface };
    const sent = [];
    const listeners = new Set();
    const state = {
        downloadDestinationPrompts: new Map([["prompt-1", {}]]),
        subscribe: (listener) => (listeners.add(listener), () => listeners.delete(listener)),
    };
    const core = { state, send: async (intent) => void sent.push(intent) };
    const session = { shellWindowId: "window-1", core };
    const prompts = Object.create(WindowPrompts.prototype);
    Object.defineProperties(prompts, {
        session: { value: session },
        downloads: { value: { chooseDestination: () => chooser(prompts) } },
        choosing: { value: new Map() },
        answering: { value: new Set() },
        places: { value: { listed: new Set(["prompt-1"]), destinations: [question] } },
    });
    const settle = () => {
        state.downloadDestinationPrompts.clear();
        for (const listener of listeners) listener([]);
    };
    const begin = () => prompts.choosing.set("prompt-1", prompts.choose(question));
    return { prompts, sent, begin, settle };
}

test("a window asks again for a destination a closing window still had", async () => {
    let asked = 0;
    const { prompts, sent, begin } = asking(async (window) => {
        asked += 1;
        if (asked === 1) return false;
        await window.destinationChosen("prompt-1", "C:\\notes.txt");
        return true;
    });
    begin();
    await prompts.choosing.get("prompt-1");
    assert.equal(asked, 2);
    assert.equal(sent.length, 1);
});

test("a closing window waits for its Save dialog, or until the download stops waiting", async () => {
    let reply;
    const open = () => new Promise((resolve) => (reply = resolve));
    const { prompts, begin, settle } = asking(open);
    let done = false;
    begin();
    void prompts.destinationsChosen().then(() => (done = true));
    await new Promise((resolve) => setTimeout(resolve, 20));
    assert.equal(done, false);
    assert.equal(prompts.isAskingWhereToSave, true);
    settle();
    await new Promise((resolve) => setTimeout(resolve, 20));
    assert.equal(done, true);
    reply(true);
});

test("a question heard before the core's own change still goes to its Space's folder", async () => {
    const folder = { name: "Work", token: new TextEncoder().encode("C:\\Work") };
    const state = {
        downloadDestinationPrompts: new Map(),
        downloadPreferences: [{ spaceId: "space-1", folder }],
    };
    const folders = [];
    const shell = {
        downloadDestination: async (_prompt, _name, _asks, directory) => (folders.push(directory), { path: null }),
    };
    const surface = { suggestedFilename: "notes.txt", asksWhereToSave: false };
    const downloads = new Downloads({ shell, core: { state } });
    const prompts = { destinationChosen: async () => undefined };
    await downloads.chooseDestination(prompts, { promptId: "prompt-1", spaceId: "space-1", surface });
    assert.deepEqual(folders, ["C:\\Work"]);
});
