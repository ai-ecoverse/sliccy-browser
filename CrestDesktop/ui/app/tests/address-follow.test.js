import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

const first = "https://example.com/first";
const second = "https://example.com/second";

let server;
let AddressEdit;
let PaletteInteraction;
let PaletteSurface;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ AddressEdit } = await server.ssrLoadModule("/src/palette/AddressEdit.svelte.ts"));
    ({ PaletteInteraction } = await server.ssrLoadModule("/src/palette/PaletteInteraction.svelte.ts"));
    ({ PaletteSurface } = await server.ssrLoadModule("@crest/contracts"));
});

after(() => server?.close());

/** An address open for editing over a core that has yet to answer. */
const open = () => {
    const session = {
        shell: null,
        state: { workspaces: new Map() },
        core: { state: { subscribe: () => () => undefined }, query: () => new Promise(() => undefined) },
    };
    const origin = { windowId: "w", spaceId: "s", tabId: "t", pageId: null, surface: PaletteSurface.location };
    const source = { shown: true };
    const model = new PaletteInteraction({ session, held: 0, hasOrigin: () => source.shown }, origin, first, true);
    const replaced = [];
    model.attach({
        replaceText: (text, selectAll) => {
            replaced.push([text, selectAll]);
            model.update(text, selectAll ? 0 : text.length, text.length, false);
        },
    });
    const edit = new AddressEdit(model, {}, null);
    const shows = (address) => edit.follows(address)();
    model.update(first, 0, first.length, false);
    shows(first);
    return { model, edit, replaced, shows, source };
};

test("an open address nobody changed follows its page and lists nothing", () => {
    const { model, edit, replaced, shows } = open();
    shows(second);
    assert.equal(model.text, second);
    assert.deepEqual(replaced, [[second, true]]);
    assert.equal(edit.revealed, false);
    assert.equal(model.restoreOpeningAddress(), false);
});

test("a draft stays while its page moves, and going back gives the page's own address", () => {
    const { model, edit, replaced, shows } = open();
    model.update("draft", 5, 5, false);
    edit.reveal();
    shows(second);
    assert.equal(model.text, "draft");
    assert.deepEqual(replaced, []);
    assert.equal(model.restoreOpeningAddress(), true);
    assert.equal(model.text, second);
});

test("an open list and text still being composed stay as they are", () => {
    const listed = open();
    listed.edit.reveal();
    listed.shows(second);
    assert.equal(listed.model.text, first);

    const composed = open();
    composed.model.update("に", 1, 1, true);
    composed.shows(second);
    assert.deepEqual(composed.replaced, []);
});

test("a caret placed in the address stays, and going back gives the page's own address", () => {
    const { model, replaced, shows } = open();
    model.update(first, 8, 8, false);
    shows(second);
    assert.equal(model.text, first);
    assert.deepEqual(replaced, []);
    assert.equal(model.restoreOpeningAddress(), true);
    assert.equal(model.text, second);
});

test("another tab's address never reaches the one open", () => {
    const { model, replaced, shows, source } = open();
    source.shown = false;
    shows(second);
    assert.equal(model.text, first);
    assert.deepEqual(replaced, []);
    assert.equal(model.restoreOpeningAddress(), false);
});

test("a page without an address leaves the open one alone", () => {
    const { model, shows } = open();
    shows("");
    assert.equal(model.text, first);
});
