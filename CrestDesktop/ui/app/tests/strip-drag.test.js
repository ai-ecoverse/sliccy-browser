import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let contracts;
let core;
let asked;
let frames;
let sent;
let accepts;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    contracts = await server.ssrLoadModule("@crest/contracts");
});

after(async () => {
    delete globalThis.window;
    delete globalThis.document;
    delete globalThis.requestAnimationFrame;
    delete globalThis.getComputedStyle;
    delete globalThis.Element;
    delete globalThis.HTMLElement;
    await server?.close();
});

/** A place 40 wide and 20 tall that holds a pointer as an element does, within the strip that is its parent. */
class Place {
    constructor(slot, parentElement = null) {
        this.slot = slot;
        this.parentElement = parentElement;
    }
    places = [];
    getBoundingClientRect() {
        return { left: 100 + (this.slot ?? 0) * 50, top: 60, width: 40, height: 20 };
    }
    querySelectorAll() {
        return this.places;
    }
    closest() {
        return this.parentElement;
    }
    matches() {
        return this.parentElement.isMirrored === true;
    }
    setPointerCapture() {}
    hasPointerCapture() {
        return false;
    }
}

const settled = () => new Promise((resolve) => setImmediate(resolve));
const passFrame = () => frames.splice(0).forEach((frame) => frame());
const send = (type, values) =>
    window.dispatchEvent(
        Object.assign(new Event(type, { cancelable: true }), { pointerId: 1, clientY: 70, ...values }),
    );
const press = (place) => ({
    isPrimary: true,
    button: 0,
    pointerId: 1,
    clientX: 120,
    clientY: 70,
    currentTarget: place,
});
const moveTo = (x, y = 70) => send("pointermove", { clientX: x, clientY: y, buttons: 1 });
const letGoAt = (x, y = 70) => send("pointerup", { clientX: x, clientY: y, buttons: 0 });
const aim = (values) => ({ index: 1, shifts: [], landing: null, takesOut: false, moves: true, ...values });
const reply = async (index, answer) => {
    asked[index].resolve(answer);
    await settled();
    passFrame();
};
const stripOf = (count) => {
    const strip = new Place(null);
    strip.places = Array.from({ length: count }, (_, slot) => new Place(slot, strip));
    return strip;
};

const pins = async () => {
    const { PinnedExtensionDrag } = await server.ssrLoadModule(
        "/src/shell/ExtensionActions/PinnedExtensionDrag.svelte.ts",
    );
    const drag = new PinnedExtensionDrag(
        { core },
        { space: { id: "space", profileId: "profile" }, live: true, pinned: [{ id: "a" }, { id: "b" }, { id: "c" }] },
    );
    const { places } = stripOf(3);
    return { drag, begin: (slot = 0, values = {}) => drag.begin({ ...press(places[slot]), ...values }, slot) };
};
const pageExtensions = async () => {
    const { SiteExtensionDrag } = await server.ssrLoadModule("/src/shell/ExtensionActions/SiteExtensionDrag.svelte.ts");
    const ordered = [{ id: "a" }, { id: "b" }, { id: "c" }];
    const drag = new SiteExtensionDrag({ core }, { ordered });
    const { places } = stripOf(3);
    return { drag, begin: () => drag.begin(press(places[0]), ordered[0]) };
};
const siteActions = async () => {
    const { SiteControlActionStrip } = await server.ssrLoadModule(
        "/src/shell/SiteControl/SiteControlActionStrip.svelte.ts",
    );
    const { copyLink, share, findInPage } = contracts.SiteControlAction;
    const strip = stripOf(2);
    const element = { getBoundingClientRect: () => strip.getBoundingClientRect(), querySelector: () => strip };
    const actions = [{ action: copyLink }, { action: share }];
    const drag = new SiteControlActionStrip({ core }, { content: { actions }, element, editing: true });
    return {
        drag,
        actions: { copyLink, share, findInPage },
        begin: () => drag.begin(press(strip.places[0]), actions[0], 0),
        beginInList: (action) => drag.begin(press(new Place(9)), { action }),
    };
};

beforeEach(() => {
    asked = [];
    frames = [];
    sent = [];
    accepts = true;
    globalThis.window = new EventTarget();
    globalThis.document = Object.assign(new EventTarget(), { hidden: false });
    globalThis.requestAnimationFrame = (frame) => frames.push(frame);
    globalThis.getComputedStyle = () => ({ translate: "none" });
    core = {
        query(question) {
            const answer = Promise.withResolvers();
            asked.push({ question, ...answer });
            return answer.promise;
        },
        async sendQuietly(intent) {
            sent.push(intent);
            return accepts;
        },
    };
});

test("an item lands once, by the answer to where it was let go, even away from the strip", async () => {
    const { drag, begin } = await pins();
    begin();
    moveTo(150);
    moveTo(160);
    letGoAt(230, 900);
    await reply(0, aim());
    assert.deepEqual(sent, []);
    const { question } = asked[1];
    assert.deepEqual([question.pointer, question.grab, question.previous], [{ x: 130, y: 840 }, { x: 0, y: 0 }, 1]);
    assert.deepEqual(
        question.scene.slots.map(({ x }) => x),
        [0, 50, 100],
    );
    await reply(1, aim({ index: 2, landing: question.scene.slots[2] }));
    assert.deepEqual([sent.length, sent[0].extensionId, sent[0].beforeExtensionId], [1, "a", null]);
    // It waits in its new place until the strip's own order follows.
    assert.equal(drag.position(0), "100px");
    drag.strip.cancel();
});

test("a second finger or another button on an item leaves the one pressed first to be carried", async () => {
    for (const other of [{ isPrimary: false }, { button: 2 }]) {
        asked = [];
        const { drag, begin } = await pins();
        begin();
        begin(2, { ...other, pointerId: 2 });
        moveTo(180);
        assert.equal(asked[0].question.lifted, 0);
        drag.strip.cancel();
    }
});

test("Escape and a lost window put an item back, let go or not, and the late answer moves nothing", async () => {
    for (const lose of [() => send("keydown", { key: "Escape" }), () => send("blur")]) {
        for (const isLetGo of [false, true]) {
            asked = [];
            const { drag, begin } = await pins();
            begin();
            moveTo(180);
            if (isLetGo) letGoAt(180);
            lose();
            assert.equal(drag.strip.isCarrying, false);
            await reply(0, aim());
            assert.equal(drag.position(1), undefined);
            assert.deepEqual(sent, []);
        }
    }
});

test("an item goes back where the core moves it nowhere, refuses the question or refuses the move", async () => {
    const { CoreRejection } = await server.ssrLoadModule("@crest/core-client");
    const { drag, begin } = await pins();
    const letGo = async () => {
        begin();
        moveTo(180);
        letGoAt(180);
        await settled();
    };
    await letGo();
    await reply(0, aim({ index: 0, moves: false }));
    assert.equal(drag.strip.isCarrying, false);
    await letGo();
    asked[1].reject(new CoreRejection({ $kind: "SpaceBeingDeleted" }));
    await settled();
    passFrame();
    assert.equal(drag.strip.isCarrying, false);
    assert.deepEqual(sent, []);
    accepts = false;
    await letGo();
    await reply(2, aim());
    assert.equal(sent.length, 1);
    assert.deepEqual([drag.strip.isCarrying, drag.strip.glides], [false, true]);
});

test("a release nobody heard puts a pinned extension back and lands one of the page's where it shows", async () => {
    const pinned = await pins();
    pinned.begin();
    moveTo(180);
    send("pointermove", { clientX: 230, buttons: 0 });
    await reply(0, aim());
    assert.equal(pinned.drag.strip.isCarrying, false);
    assert.deepEqual(sent, []);
    const listed = await pageExtensions();
    listed.begin();
    moveTo(180);
    await reply(1, aim());
    send("pointermove", { clientX: 230, buttons: 0 });
    await settled();
    assert.equal(asked.length, 2);
    assert.deepEqual(sent[0].extensionIds, ["b", "a", "c"]);
    listed.drag.strip.cancel();
});

test("an action leaves the row only where the core takes it out, and goes back for its last", async () => {
    const { drag, actions, begin } = await siteActions();
    begin();
    moveTo(120, 200);
    letGoAt(120, 200);
    await reply(0, aim({ index: null, takesOut: true, moves: false }));
    assert.deepEqual([sent.length, sent[0].$kind, sent[0].action], [1, "RemoveSiteControlTopAction", actions.copyLink]);
    assert.equal(drag.drag.carried, null);
    drag.drag.cancel();
    begin();
    moveTo(120, 200);
    letGoAt(120, 200);
    await reply(1, aim({ index: null, moves: false }));
    assert.deepEqual([sent.length, drag.drag.isCarrying], [1, false]);
});

test("an action from the list is brought in where it was let go, on top already or not", async () => {
    const { drag, actions, beginInList } = await siteActions();
    beginInList(actions.findInPage);
    moveTo(180);
    letGoAt(180);
    assert.deepEqual([asked[0].question.lifted, asked[0].question.broughtIn], [null, true]);
    await reply(0, aim());
    assert.deepEqual([sent[0].$kind, sent[0].index], ["MoveSiteControlTopAction", 1]);
    drag.drag.cancel();
    beginInList(actions.share);
    moveTo(180);
    assert.deepEqual([asked[1].question.lifted, asked[1].question.broughtIn], [1, true]);
    await reply(1, aim({ index: null, moves: false }));
    assert.equal(drag.drag.hides(1), false);
    drag.drag.cancel();
});

test("a split card takes the row's place it last had wherever it is let go, and every exit lets its row go", async () => {
    globalThis.Element = globalThis.HTMLElement = Place;
    const { SplitCardDrag } = await server.ssrLoadModule("/src/shell/SplitCardDrag.svelte.ts");
    const { PointerHold } = await server.ssrLoadModule("/src/shell/PointerHold.ts");
    const moves = [];
    const cards = { groupId: "group", tabIds: ["a", "b"], shares: [0.5, 0.5] };
    const split = {
        session: { core },
        prepareMove: () => true,
        move: async (spaceId, _, tabId, index) => moves.push([spaceId, tabId, index]),
    };
    const drag = new SplitCardDrag(split, { carrying: { spaceId: "space", enabled: true }, cards, memberRowWidth: 90 });
    const row = stripOf(2);
    row.focus = () => {};
    row.places.forEach((card, slot) => Object.assign(card, { dataset: { tabId: cards.tabIds[slot] } }));
    const target = Object.assign(new Place(0), { closest: () => row.places[0] });
    const taps = { pointerType: "mouse", isTrusted: true, target, preventDefault() {}, stopPropagation() {} };
    const begin = () => drag.begin({ ...press(row), ...taps });
    for (const lose of [() => send("keydown", { key: "Escape" }), () => send("blur"), () => drag.strip.cancel()]) {
        begin();
        assert.deepEqual([drag.active, PointerHold.shared.isHeld], [true, true]);
        moveTo(180);
        lose();
        assert.deepEqual([drag.active, PointerHold.shared.isHeld], [false, false]);
        await reply(asked.length - 1, aim());
    }
    assert.deepEqual(moves, []);
    begin();
    letGoAt(180, 900);
    await reply(asked.length - 1, aim());
    assert.deepEqual(moves, [["space", "a", 1]]);
    assert.deepEqual([drag.active, PointerHold.shared.isHeld], [false, false]);
});
