import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { build } from "vite";

const root = fileURLToPath(new URL("../", import.meta.url));
const entry = `${root}tests/tab-icon.svelte.js`;

/** Views follow the core only in Svelte's browser build, so the icon is built for one. */
const source = `
    import { EngineStandInIcon, PagePhase } from "@crest/contracts";
    import { flushSync } from "svelte";
    import { TabIconImage } from "${root}src/TabIconImage.svelte.ts";
    import { TabIconStore } from "${root}src/TabIconStore.ts";
    export { EngineStandInIcon, flushSync, PagePhase, TabIconStore };
    export class View {
        version = $state(0);
        constructor(input) {
            const view = this;
            const session = { ...input.session, get coreVersion() { return view.version; } };
            this.stop = $effect.root(() => { this.icon = new TabIconImage({ ...input, session }); });
        }
    }
`;

let app;
let kept;
let digests;

const settle = async () => {
    for (let turn = 0; turn < 5; turn += 1) await new Promise((resolve) => setImmediate(resolve));
    app.flushSync();
};

before(async () => {
    const built = await build({
        root,
        logLevel: "silent",
        plugins: [
            {
                name: "tab-icon-entry",
                enforce: "pre",
                resolveId: (id) => (id === entry ? entry : null),
                load: (id) => (id === entry ? source : null),
            },
        ],
        build: { write: false, minify: false, lib: { entry, formats: ["es"], fileName: "tab-icon" } },
    });
    const { code } = [built].flat()[0].output.find((output) => output.isEntry);
    app = await import(`data:text/javascript;base64,${Buffer.from(code).toString("base64")}`);
});

beforeEach(() => {
    kept = [];
    app.TabIconStore.shared.stored = async () => null;
    app.TabIconStore.shared.keep = async (_tabId, _address, image) => void kept.push(image[0]);
    // The image of a single 0 is the globe an engine shows until the site's icon arrives.
    digests = globalThis.crypto.subtle.digest;
    globalThis.crypto.subtle.digest = async (_name, image) =>
        image[0] === 0 ? Uint8Array.from(Buffer.from(app.EngineStandInIcon.chromiumGlobe.digest, "hex")).buffer : image;
});

after(() => {
    if (digests) globalThis.crypto.subtle.digest = digests;
});

test("a tab takes its site's own icon once it replaces the engine's globe, and keeps only that one", async () => {
    let image = 0;
    let asked = 0;
    const page = { phase: app.PagePhase.live, live: { isLoading: false } };
    const state = { pages: new Map([["page", page]]), pageIcons: new Map([["page", 1]]) };
    const request = async () => {
        asked += 1;
        return { image: new Uint8Array([image]) };
    };
    const view = new app.View({
        session: { shell: {}, core: { state, request } },
        tab: { id: "moss", faviconUrl: "https://moss.example/" },
        pageId: "page",
    });
    app.flushSync();
    await settle();
    const globe = view.icon.current;
    assert.ok(globe);
    assert.deepEqual(kept, []);

    // The site's icon arrives for the same address.
    image = 7;
    state.pageIcons.set("page", 2);
    view.version += 1;
    await settle();
    assert.notEqual(view.icon.current, globe);
    assert.deepEqual(kept, [7]);

    // Any other change of the core asks nothing.
    const own = view.icon.current;
    view.version += 1;
    await settle();
    assert.equal(asked, 2);

    // The page reloads: the globe comes back first, and the tab keeps its icon.
    image = 0;
    state.pageIcons.set("page", 3);
    view.version += 1;
    await settle();
    assert.equal(asked, 3);
    assert.equal(view.icon.current, own);
    assert.deepEqual(kept, [7]);
    view.stop();
});
