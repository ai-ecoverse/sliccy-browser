import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let TabIconImages;
let flushSync;
let toStore;

before(async () => {
    // Views follow what they read only in Svelte's browser build.
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
        ssr: { noExternal: ["svelte", "esm-env"], resolve: { conditions: ["browser", "development"] } },
    });
    ({ TabIconImages } = await server.ssrLoadModule("/src/TabIconImages.ts"));
    ({ flushSync } = await server.ssrLoadModule("svelte"));
    ({ toStore } = await server.ssrLoadModule("svelte/store"));
});

after(async () => {
    await server?.close();
});

/** What a view reading `read` shows, each time it changes. */
const shown = (read) => {
    const values = [];
    const stop = toStore(read).subscribe((value) => values.push(value));
    return { values, stop };
};

test("a row shown before its tab's icon is drawn wears the icon once it is", () => {
    const row = shown(() => TabIconImages.cached("moss"));
    const drawing = shown(() => TabIconImages.shared.drawnFor("moss")?.url ?? null);
    const url = TabIconImages.shared.adopt(
        "moss",
        { key: "stored", address: "https://moss.example/" },
        new Uint8Array([1]),
    );
    flushSync();
    assert.deepEqual(row.values, [null, url]);
    // What draws the icons doesn't follow them.
    assert.deepEqual(drawing.values, [null]);
    row.stop();
    drawing.stop();
});
