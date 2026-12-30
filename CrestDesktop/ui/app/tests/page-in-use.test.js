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
    delete globalThis.window;
    delete globalThis.document;
    delete globalThis.HTMLEmbedElement;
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

test("a press on the interface keeps the keyboard, and an embed that takes it shows its page", async () => {
    const shown = [];
    const element = new EventTarget();
    globalThis.window = new EventTarget();
    globalThis.HTMLEmbedElement = class {};
    globalThis.document = { activeElement: {}, body: {} };
    const page = Object.create(PageInUse.prototype);
    Object.defineProperty(page, "sized", { value: element });
    Object.defineProperty(page, "isWindowActive", { value: true });
    Object.assign(page, {
        session: { core: {} },
        source: { pageId: "page-1", element },
        select: () => {},
        show: (pageId) => shown.push(pageId),
    });
    const stop = page.follow();

    // The page had the keyboard. A press gives it to the interface, which tells the window and then the embed.
    window.dispatchEvent(new Event("focus"));
    element.dispatchEvent(new Event("focus"));
    assert.deepEqual(shown, []);

    // Later the embed itself takes the keyboard, as when Find closes.
    await new Promise((next) => setTimeout(next, 5));
    element.dispatchEvent(new Event("focus"));
    assert.deepEqual(shown, ["page-1"]);

    stop();
    element.dispatchEvent(new Event("focus"));
    assert.deepEqual(shown, ["page-1"]);
});

test("a window that comes into use during a drag leaves the keyboard with the drag", async () => {
    const { PointerHold } = await server.ssrLoadModule("/src/shell/PointerHold.ts");
    const told = [];
    const element = new EventTarget();
    globalThis.window = new EventTarget();
    globalThis.HTMLEmbedElement = class {};
    // The dragged row has left its list, so nothing in the interface holds the focus.
    const body = {};
    globalThis.document = { activeElement: body, body };
    const page = Object.create(PageInUse.prototype);
    Object.defineProperty(page, "sized", { value: element });
    Object.defineProperty(page, "isWindowActive", { value: true });
    Object.assign(page, {
        session: { core: {} },
        source: { pageId: "page-1", element },
        select: () => told.push("select"),
        show: () => told.push("show"),
    });

    const release = PointerHold.shared.take();
    page.follow()();
    assert.deepEqual(told, ["select"]);

    release();
    page.follow()();
    assert.deepEqual(told, ["select", "show"]);
});
