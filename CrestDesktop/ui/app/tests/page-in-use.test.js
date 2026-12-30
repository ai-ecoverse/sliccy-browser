import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let PageInUse;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ PageInUse } = await server.ssrLoadModule("/src/shell/PageInUse.svelte.ts"));
});

after(() => {
    delete globalThis.ResizeObserver;
    delete globalThis.requestAnimationFrame;
    delete globalThis.cancelAnimationFrame;
    return server?.close();
});

/** Follows a laid out embed whose page has its size once `answers` says so, and counts the times it was asked. */
async function sizedAfter(answers) {
    globalThis.ResizeObserver = class {
        constructor(report) {
            this.report = report;
        }
        observe() {
            queueMicrotask(this.report);
        }
        disconnect() {}
    };
    globalThis.requestAnimationFrame = (run) => setTimeout(run, 0);
    globalThis.cancelAnimationFrame = (frame) => clearTimeout(frame);
    const element = { offsetWidth: 964, offsetHeight: 705 };
    let asked = 0;
    const page = Object.create(PageInUse.prototype);
    Object.assign(page, {
        session: { shell: {}, core: { request: async () => answers(++asked) } },
        source: { pageId: "page-1", element },
    });
    Object.defineProperty(page, "sized", { value: null, writable: true });
    page.awaitSize();
    const until = performance.now() + 5000;
    while (page.sized !== element && performance.now() < until) await new Promise((next) => setTimeout(next, 1));
    assert.equal(page.sized, element);
    return asked;
}

test("a page shows only once the engine has given it the embed's size", async () => {
    assert.equal(await sizedAfter((asked) => asked === 12), 12);
});

test("a page whose size never comes still shows", async () => {
    assert.equal(await sizedAfter(() => false), PageInUse.sizeFrames);
});
