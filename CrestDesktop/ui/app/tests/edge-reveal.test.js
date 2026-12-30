import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let modules;
let frames;
let shell;
let reveal;
let stop;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    const { LayoutEdge } = await server.ssrLoadModule("@crest/contracts");
    const { EdgeReveal } = await server.ssrLoadModule("/src/shell/Layout/EdgeReveal.svelte.ts");
    modules = { LayoutEdge, EdgeReveal };
});

after(async () => {
    delete globalThis.window;
    delete globalThis.document;
    delete globalThis.HTMLEmbedElement;
    delete globalThis.innerWidth;
    delete globalThis.innerHeight;
    delete globalThis.requestAnimationFrame;
    delete globalThis.cancelAnimationFrame;
    await server?.close();
});

/** Starts a title bar 52 tall that hides, in a window 1000 by 800, with the pointer in the page. */
beforeEach((context) => {
    context.mock.timers.enable({ apis: ["setTimeout"] });
    frames = [];
    globalThis.window = new EventTarget();
    globalThis.document = { documentElement: new EventTarget(), elementFromPoint: () => null };
    globalThis.HTMLEmbedElement = class extends EventTarget {};
    globalThis.innerWidth = 1000;
    globalThis.innerHeight = 800;
    globalThis.requestAnimationFrame = (frame) => frames.push(frame);
    globalThis.cancelAnimationFrame = () => {};
    shell = {
        frame: { active: true },
        trackCaptionPointer: () => Promise.resolve(),
        subscribeFrame: (report) => {
            shell.report = report;
            return () => {};
        },
    };
    reveal = new modules.EdgeReveal({
        shell,
        appearance: { current: { sidebarRevealWidth: 14, sidebarRevealDelay: 100 } },
        edge: modules.LayoutEdge.top,
        hides: true,
        isNeeded: false,
        showsMenu: false,
    });
    reveal.element = { offsetHeight: 52, offsetWidth: 1000, contains: () => false };
    stop?.();
    stop = reveal.follow();
    move(500, 400);
});

const passFrame = () => frames.splice(0).forEach((frame) => frame());
const at = (type, x, y) => Object.assign(new Event(type), { clientX: x, clientY: y });
const move = (x, y) => window.dispatchEvent(at("pointermove", x, y));
const leave = (x, y) => document.documentElement.dispatchEvent(at("mouseleave", x, y));
const caption = (y) => {
    shell.frame = { active: true, captionHovered: true, captionPointerFractionY: y / innerHeight };
    shell.report();
};
const captionEnds = () => {
    shell.frame = { active: true, captionHovered: false };
    shell.report();
};
const leavesAbove = () => {
    shell.frame = { active: true, captionHovered: false, captionLeftAbove: true };
    shell.report();
};
const wait = (context, time) => {
    passFrame();
    context.mock.timers.tick(time);
    passFrame();
};
const bringOut = (context) => {
    caption(2);
    wait(context, 100);
    assert.equal(reveal.isConcealed, false);
};

test("a page's move that arrives after the caption's report doesn't stop the title bar coming out", (context) => {
    caption(2);
    move(500, 120);
    leave(500, 120);
    wait(context, 100);
    assert.equal(reveal.isConcealed, false);
    move(500, 200);
    wait(context, 0);
    assert.equal(reveal.isConcealed, false);
});

test("the first reach out of a page brings the title bar out, though the page's leave is heard after it", (context) => {
    reveal.dismiss(false);
    reveal.reach();
    leave(500, 2);
    move(500, 2);
    wait(context, 100);
    assert.equal(reveal.isConcealed, false);
});

test("a pointer that only passes the top edge doesn't bring the title bar out", (context) => {
    caption(2);
    move(500, 200);
    captionEnds();
    wait(context, 200);
    assert.equal(reveal.isConcealed, true);
});

test("the title bar goes away once the pointer is back on the page, and stays for one on its buttons", (context) => {
    bringOut(context);
    move(500, 30);
    captionEnds();
    wait(context, 0);
    assert.equal(reveal.isConcealed, false);
    leave(500, 20);
    wait(context, 0);
    assert.equal(reveal.isConcealed, false, "Windows takes the pointer before it reports the caption");
    caption(20);
    move(500, 400);
    captionEnds();
    wait(context, 0);
    assert.equal(reveal.isConcealed, true);
});

test("the title bar goes away when the pointer leaves through a side", (context) => {
    bringOut(context);
    move(3, 30);
    captionEnds();
    leave(-6, 30);
    wait(context, 100);
    assert.equal(reveal.isConcealed, true);
});

test("a leave that arrives after the caption's report doesn't hold the title bar out", (context) => {
    for (const events of [
        () => [leave(990, 20), captionEnds()],
        () => [captionEnds(), leave(990, 20)],
        () => [leave(1006, 20), captionEnds()],
    ]) {
        bringOut(context);
        caption(20);
        events();
        wait(context, 100);
        assert.equal(reveal.isConcealed, true);
        move(500, 400);
    }
});

test("a press on the page that closes a popover of the title bar's keeps its click, and the title bar goes", (context) => {
    bringOut(context);
    move(500, 30);
    captionEnds();
    wait(context, 0);
    reveal.source.showsMenu = true;
    const press = new Event("focusin");
    Object.defineProperty(press, "target", { value: new HTMLEmbedElement() });
    window.dispatchEvent(press);
    reveal.source.showsMenu = false;
    assert.equal(reveal.tracksRetreat, false, "nothing covers the page between the press and its release");
    reveal.retreatSoon();
    wait(context, 0);
    assert.equal(reveal.isConcealed, true);
    bringOut(context);
    assert.equal(reveal.tracksRetreat, true);
});

test("a pointer that leaves through a side beside the top edge doesn't bring the title bar out", (context) => {
    move(3, 10);
    reveal.reach();
    leave(-6, 10);
    wait(context, 200);
    assert.equal(reveal.isConcealed, true);
});

test("the title bar stays out for a pointer that leaves over the top, until it is back on the page", (context) => {
    const exits = {
        "in one step": () => [leavesAbove(), leave(500, 30)],
        "in one step, the page hearing it first": () => [leave(500, 30), leavesAbove()],
        "in several steps": () => [
            caption(20),
            move(500, 30),
            caption(3),
            leavesAbove(),
            move(500, 30),
            leave(500, 30),
        ],
        slowly: () => {
            for (const depth of [20, 10, 2]) {
                caption(depth);
                wait(context, 50);
            }
            captionEnds();
            leavesAbove();
        },
    };
    for (const [name, exit] of Object.entries(exits)) {
        bringOut(context);
        move(500, 30);
        captionEnds();
        exit();
        wait(context, 500);
        assert.equal(reveal.isConcealed, false, name);
        move(500, 400);
        captionEnds();
        wait(context, 0);
        assert.equal(reveal.isConcealed, true, `${name}, then back on the page`);
    }
});

test("a title bar dismissed while the pointer is over the window's top stays away", (context) => {
    bringOut(context);
    leavesAbove();
    wait(context, 0);
    reveal.dismiss(false);
    shell.report();
    wait(context, 200);
    assert.equal(reveal.isConcealed, true);
});

test("the title bar stays out for a fast exit over the top from a window button, which the shell never reports", (context) => {
    bringOut(context);
    move(870, 20);
    captionEnds();
    wait(context, 0);
    leave(870, -40);
    wait(context, 500);
    shell.report();
    wait(context, 500);
    assert.equal(reveal.isConcealed, false);
    move(500, 400);
    wait(context, 0);
    assert.equal(reveal.isConcealed, true);
});

test("the title bar holds still on a slow way out over a top corner", (context) => {
    bringOut(context);
    move(995, 10);
    captionEnds();
    move(999, 6);
    leave(1001, 5);
    wait(context, 16);
    assert.equal(reveal.isConcealed, false, "after the page's leave");
    wait(context, 50);
    assert.equal(reveal.isConcealed, false, "before the corner");
    caption(2);
    wait(context, 200);
    assert.equal(reveal.isConcealed, false, "over the corner");
    leavesAbove();
    wait(context, 200);
    assert.equal(reveal.isConcealed, false, "over the top");
    move(500, 400);
    captionEnds();
    wait(context, 0);
    assert.equal(reveal.isConcealed, true);
});
