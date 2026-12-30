import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

const doubles = ["Element", "HTMLElement", "HTMLEmbedElement", "HTMLInputElement"];

let server;
let SurfaceFocus;
let host;

/** Stands in for an element that can hold the keyboard of `host`. */
class Focusable extends EventTarget {
    isConnected = true;
    inert = false;
    ownerDocument = host;
    children = [];

    contains(other) {
        return other === this || this.children.includes(other);
    }

    matches() {
        return false;
    }

    closest() {
        return null;
    }

    focus() {
        const from = host.activeElement;
        host.activeElement = this;
        const surface = host.surface?.contains(this) ? host.surface : this;
        const event = new Event("focusin");
        event.relatedTarget = from === host.body ? null : from;
        surface.dispatchEvent(event);
    }

    /** Leaves the document, which takes the keyboard to the body as a browser does. */
    remove() {
        this.isConnected = false;
        if (this.contains(host.activeElement)) host.activeElement = host.body;
    }
}

class Page extends Focusable {}
class Field extends Focusable {}

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ SurfaceFocus } = await server.ssrLoadModule("/src/shell/SurfaceFocus.ts"));
});

after(async () => {
    for (const name of [...doubles, "document"]) delete globalThis[name];
    await server?.close();
});

beforeEach(() => {
    globalThis.Element = Focusable;
    globalThis.HTMLElement = Focusable;
    globalThis.HTMLEmbedElement = Page;
    globalThis.HTMLInputElement = Field;
    host = Object.assign(new EventTarget(), { querySelector: () => null });
    host.body = new Focusable();
    host.activeElement = host.body;
});

/** A question that opened by itself, with one answer to press. */
const question = () => {
    const surface = new Focusable();
    const answer = new Focusable();
    surface.children.push(answer);
    host.surface = surface;
    return { surface, answer, close: SurfaceFocus.holdUnlessTyping()(surface) };
};

test("a question that opened over a closing palette hands the keyboard back to the page", async () => {
    const page = new Page();
    const field = new Field();
    field.focus();
    const { surface, answer, close } = question();
    await Promise.resolve();
    assert.equal(host.activeElement, field);

    page.focus();
    field.remove();
    answer.focus();
    close();
    surface.remove();
    await Promise.resolve();
    assert.equal(host.activeElement, page);
});

test("a question that opened over the page hands the keyboard back to it", async () => {
    const page = new Page();
    page.focus();
    const { surface, answer, close } = question();
    answer.focus();
    close();
    surface.remove();
    await Promise.resolve();
    assert.equal(host.activeElement, page);
});

test("a question whose first holder is gone gives the page the keyboard", async () => {
    const page = new Page();
    globalThis.document = { querySelector: () => page };
    const field = new Field();
    field.focus();
    const { surface, answer, close } = question();
    field.remove();
    answer.focus();
    close();
    surface.remove();
    await Promise.resolve();
    assert.equal(host.activeElement, page);
});
