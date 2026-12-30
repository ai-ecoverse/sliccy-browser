import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let WindowForwarding;
let WindowBroughtForward;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ WindowForwarding } = await server.ssrLoadModule("/src/shell/WindowForwarding.ts"));
    ({ WindowBroughtForward } = await server.ssrLoadModule("@crest/contracts"));
});

after(() => server?.close());

/** A channel whose other end is the test: `hear` delivers what another window reports. */
function frontChannel() {
    return {
        sent: [],
        postMessage(report) {
            this.sent.push(report);
        },
        close: () => undefined,
        hear(windowId, active) {
            this.onmessage({ data: { windowId, active } });
        },
    };
}

/** A Quick Window's frame `frame-1` beside the browser window `window-1`, which counts how often it comes forward. */
function quickWindow(active) {
    const frames = new Set();
    const shell = {
        frame: { active },
        raised: 0,
        focusWindow: async () => ((shell.raised += 1), true),
        subscribeFrame: (listener) => (frames.add(listener), () => frames.delete(listener)),
        turn(isActive) {
            shell.frame = { active: isActive };
            for (const listener of frames) listener();
        },
    };
    let tell = () => undefined;
    const state = {
        subscribe(listener) {
            tell = listener;
            return () => (tell = () => undefined);
        },
    };
    const session = { shell, shellWindowId: "frame-1", windowId: "window-1", core: { state } };
    return { shell, session, bring: (windowId) => tell([WindowBroughtForward({ windowId })]) };
}

test("a Quick Window comes forward for its own frame, not for the window beside it", () => {
    const { shell, session, bring } = quickWindow(false);
    const stop = WindowForwarding.follow(session, frontChannel());
    bring("window-1");
    assert.equal(shell.raised, 0);
    bring("frame-1");
    assert.equal(shell.raised, 1);
    stop();
    bring("frame-1");
    assert.equal(shell.raised, 1);
});

test("a window already in front stays as it is", () => {
    const { shell, session, bring } = quickWindow(true);
    WindowForwarding.follow(session, frontChannel());
    bring("frame-1");
    assert.equal(shell.raised, 0);
});

/** A window the core just brought forward, on a clock the test moves. */
function broughtForward(context) {
    context.mock.timers.enable({ apis: ["setTimeout"] });
    let now = 0;
    context.mock.method(performance, "now", () => now);
    const channel = frontChannel();
    const { shell, session, bring } = quickWindow(false);
    const stop = WindowForwarding.follow(session, channel);
    bring("frame-1");
    shell.turn(true);
    const wait = (milliseconds) => {
        now += milliseconds;
        context.mock.timers.tick(milliseconds);
    };
    return { shell, channel, stop, wait };
}

test("a window returns past the Crest window that takes the front as it comes forward", (context) => {
    const { shell, channel, wait } = broughtForward(context);
    shell.turn(false);
    channel.hear("window-2", true);
    wait(100);
    assert.equal(shell.raised, 2);
});

test("a window leaves the front to another program", (context) => {
    const { shell, channel, wait } = broughtForward(context);
    channel.hear("window-2", false);
    shell.turn(false);
    wait(100);
    assert.equal(shell.raised, 1);
    // Another Crest window had the front only on the way to that program.
    channel.hear("window-2", true);
    wait(10);
    channel.hear("window-2", false);
    wait(100);
    assert.equal(shell.raised, 1);
});

test("a window leaves the front to the Crest window a person chooses later", (context) => {
    const { shell, channel, wait } = broughtForward(context);
    wait(600);
    shell.turn(false);
    channel.hear("window-2", true);
    wait(100);
    assert.equal(shell.raised, 1);
});

test("a window tells the others when it gains and loses the front, and when it goes", (context) => {
    const { shell, channel, stop } = broughtForward(context);
    shell.turn(false);
    shell.turn(true);
    stop();
    assert.deepEqual(
        channel.sent.map((report) => report.active),
        [true, false, true, false],
    );
});
