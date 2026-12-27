import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let drag;
let asked;
let frames;
let landed;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
});

after(async () => {
    drag?.cancel();
    delete globalThis.window;
    delete globalThis.document;
    delete globalThis.requestAnimationFrame;
    await server?.close();
});

const settled = () => new Promise((resolve) => setImmediate(resolve));
const passFrame = () => frames.splice(0).forEach((frame) => frame());
const send = (type, values) =>
    window.dispatchEvent(Object.assign(new Event(type, { cancelable: true }), { pointerId: 1, clientY: 0, ...values }));
const card = {
    dataset: { spaceId: "alone" },
    closest: () => card,
    setPointerCapture() {},
    hasPointerCapture: () => false,
};
const press = () =>
    drag.pressCard({ isPrimary: true, button: 0, pointerId: 1, clientX: 0, clientY: 0, currentTarget: card });
const moveTo = (x) => send("pointermove", { clientX: x, buttons: 1 });
const letGoAt = (x) => send("pointerup", { clientX: x, buttons: 0 });
const aim = (values) => ({
    carried: ["alone"],
    order: ["work", "alone", "sub"],
    places: [],
    shownTravel: 0,
    strain: 0,
    isOut: false,
    joins: null,
    separates: false,
    moves: true,
    ...values,
});
const reply = async (index, answer) => {
    asked[index].resolve(answer);
    await settled();
};

beforeEach(async () => {
    asked = [];
    frames = [];
    landed = [];
    globalThis.window = new EventTarget();
    globalThis.document = Object.assign(new EventTarget(), { hidden: false });
    globalThis.requestAnimationFrame = (frame) => frames.push(frame);
    const { SpaceBoardDrag } = await server.ssrLoadModule("/src/library/SpaceBoard/SpaceBoardDrag.svelte.ts");
    const query = (question) => {
        const answer = Promise.withResolvers();
        asked.push({ question, ...answer });
        return answer.promise;
    };
    drag = new SpaceBoardDrag({
        session: { workspaceId: "workspace", core: { query } },
        groups: [["work", "sub"], ["alone"]],
        stride: 100,
        scroll: 0,
        carriesCards: true,
        land: (spaceId, landing) => landed.push([spaceId, landing]),
    });
});

test("a card lands once, by the answer to where it was let go and never by an older one", async () => {
    press();
    moveTo(50);
    moveTo(-20);
    letGoAt(-100);
    assert.equal(drag.offset("alone"), -100);
    await reply(0, aim({ joins: "work", isOut: true }));
    assert.deepEqual(landed, []);
    press();
    passFrame();
    assert.deepEqual(
        asked.map(({ question }) => [question.travel, question.isOut]),
        [
            [0.5, false],
            [-1, true],
        ],
    );
    const landing = aim();
    await reply(1, landing);
    assert.deepEqual(landed, [["alone", landing]]);
    assert.equal(drag.isCarrying, false);
});

test("Escape or a lost window while a card waits to land keeps it out of any group", async () => {
    const ends = [() => send("keydown", { key: "Escape" }), () => send("blur")];
    for (const [index, end] of ends.entries()) {
        press();
        moveTo(-100);
        letGoAt(-100);
        assert.equal(drag.isCarrying, true);
        end();
        assert.equal(drag.isCarrying, false);
        await reply(index, aim({ joins: "work" }));
        passFrame();
        assert.deepEqual(landed, []);
        assert.equal(drag.order, null);
    }
});

test("a card goes back when it was let go where it came from or the core has no answer", async () => {
    press();
    moveTo(50);
    letGoAt(0);
    await reply(0, aim());
    passFrame();
    await reply(1, aim({ moves: false }));
    assert.equal(drag.isCarrying, false);
    passFrame();
    press();
    moveTo(-100);
    letGoAt(-100);
    const { CoreRejection } = await server.ssrLoadModule("@crest/core-client");
    asked[2].reject(new CoreRejection({ $kind: "SpaceBeingDeleted" }));
    await settled();
    assert.equal(drag.isCarrying, false);
    assert.deepEqual(landed, []);
});
