import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let WindowForwarding;
let WindowBroughtForward;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ WindowForwarding } = await server.ssrLoadModule("/src/shell/WindowForwarding.ts"));
    ({ WindowBroughtForward } = await server.ssrLoadModule("@crest/contracts"));
});

after(() => server?.close());

/** A Quick Window's frame `frame-1` beside the browser window `window-1`, which counts how often it comes forward. */
function quickWindow(active) {
    const shell = { frame: { active }, raised: 0, focusWindow: async () => ((shell.raised += 1), true) };
    let tell = () => undefined;
    const state = {
        subscribe(listener) {
            tell = listener;
            return () => (tell = () => undefined);
        },
    };
    const session = { shell, shellWindowId: "frame-1", windowId: "window-1", core: { state } };
    return { shell, session, bring: (windowId) => tell([WindowBroughtForward({ windowId })]) };
}

test("a Quick Window comes forward for its own frame, not for the window beside it", () => {
    const { shell, session, bring } = quickWindow(false);
    const stop = WindowForwarding.follow(session);
    bring("window-1");
    assert.equal(shell.raised, 0);
    bring("frame-1");
    assert.equal(shell.raised, 1);
    stop();
    bring("frame-1");
    assert.equal(shell.raised, 1);
});

test("a window already in front stays as it is", () => {
    const { shell, session, bring } = quickWindow(true);
    WindowForwarding.follow(session);
    bring("frame-1");
    assert.equal(shell.raised, 0);
});
