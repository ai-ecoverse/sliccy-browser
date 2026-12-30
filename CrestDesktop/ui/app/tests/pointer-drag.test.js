import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let drag;
let tile;
let calls;
let dropWait;
let liftable;
let inUse;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
});

after(async () => {
    delete globalThis.window;
    delete globalThis.document;
    await server?.close();
});

/** A tile that holds a pointer as an element does. */
class Tile {
    held = null;
    setPointerCapture(pointerId) {
        this.held = pointerId;
    }
    hasPointerCapture(pointerId) {
        return this.held === pointerId;
    }
    releasePointerCapture() {
        this.held = null;
    }
}

const send = (target, type, values) => {
    const event = Object.assign(new Event(type, { cancelable: true }), values);
    target.dispatchEvent(event);
    return event;
};
const pointer = (type, x, y, values) =>
    send(window, type, { pointerId: 1, clientX: x, clientY: y, buttons: type === "pointerup" ? 0 : 1, ...values });
const press = (x, y) =>
    drag.begin({ isPrimary: true, button: 0, pointerId: 1, clientX: x, clientY: y, currentTarget: tile });
const settled = () => new Promise((resolve) => setImmediate(resolve));
const click = { detail: 1 };

beforeEach(async () => {
    globalThis.window = new EventTarget();
    globalThis.document = Object.assign(new EventTarget(), { hidden: false });
    const { PointerDrag } = await server.ssrLoadModule("/src/core/PointerDrag.svelte.ts");
    const { LiftDistance } = await server.ssrLoadModule("/src/core/LiftDistance.ts");
    tile = new Tile();
    calls = [];
    dropWait = undefined;
    liftable = true;
    inUse = false;
    drag = new PointerDrag(
        {
            canLift: () => liftable,
            staysInUse: () => inUse,
            lift: (pressed) => {
                calls.push("lift");
                return pressed;
            },
            follow: ({ x }) => calls.push(x),
            drop: () => {
                calls.push("drop");
                return dropWait;
            },
            putBack: () => calls.push("putBack"),
        },
        LiftDistance.across(4),
    );
});

test("a press lifts once it moves far enough, follows, drops where it was let go and is no click", async () => {
    press(10, 10);
    pointer("pointermove", 13, 40);
    pointer("pointermove", 50, 10, { pointerId: 2 });
    assert.deepEqual(calls, []);
    pointer("pointermove", 14, 10);
    pointer("pointerup", 30, 10);
    assert.equal(drag.activates(click), false);
    assert.equal(drag.activates({ detail: 0 }), true);
    await settled();
    assert.deepEqual(calls, ["lift", 14, 30, "drop"]);
    assert.equal(drag.isLifted, false);
    assert.equal(tile.held, null);
});

test("a press that never lifts stays a click and leaves Escape to the window", () => {
    press(10, 10);
    assert.equal(send(window, "keydown", { key: "Escape" }).defaultPrevented, false);
    pointer("pointerup", 11, 10);
    assert.deepEqual(calls, []);
    assert.equal(drag.activates(click), true);
});

test("a press that cannot be carried leaves the pointer free and stays a click, even after a drag", async () => {
    press(10, 10);
    pointer("pointermove", 20, 10);
    pointer("pointerup", 20, 10);
    await settled();
    calls = [];
    liftable = false;
    press(10, 10);
    assert.equal(tile.held, null);
    pointer("pointermove", 60, 10);
    pointer("pointerup", 60, 10);
    assert.deepEqual(calls, []);
    assert.equal(drag.activates(click), true);
});

test("Escape, a lost window and a lost pointer each put the lifted thing back once", () => {
    const ends = [
        () => assert.equal(send(window, "keydown", { key: "Escape" }).defaultPrevented, true),
        () => send(window, "blur"),
        () => {
            document.hidden = true;
            send(document, "visibilitychange");
        },
        () => pointer("pointercancel", 0, 0),
        () => pointer("lostpointercapture", 0, 0, { buttons: 0 }),
        () => pointer("pointermove", 60, 10, { buttons: 0 }),
    ];
    for (const end of ends) {
        calls = [];
        press(10, 10);
        pointer("pointermove", 20, 10);
        end();
        pointer("pointerup", 40, 10);
        assert.deepEqual(calls, ["lift", 20, "putBack"]);
        assert.equal(drag.activates(click), false);
        assert.equal(tile.held, null);
    }
});

test("a drag goes on when a page of the window takes the keyboard, before the lift or after", async () => {
    inUse = true;
    press(10, 10);
    send(window, "blur");
    pointer("pointermove", 20, 10);
    send(window, "blur");
    pointer("pointermove", 40, 10);
    pointer("pointerup", 40, 10);
    await settled();
    assert.deepEqual(calls, ["lift", 20, 40, "drop"]);
});

test("a drop that waits can still be put back, and later moves leave it alone", async () => {
    const wait = Promise.withResolvers();
    dropWait = wait.promise;
    press(10, 10);
    pointer("pointermove", 20, 10);
    pointer("pointerup", 20, 10);
    pointer("lostpointercapture", 20, 10, { buttons: 0 });
    pointer("pointermove", 90, 10, { buttons: 0 });
    await settled();
    assert.equal(drag.isLifted, true);
    assert.equal(drag.activates(click), false);
    send(window, "keydown", { key: "Escape" });
    wait.resolve();
    await settled();
    assert.deepEqual(calls, ["lift", 20, "drop", "putBack"]);
    assert.equal(drag.isLifted, false);
});
