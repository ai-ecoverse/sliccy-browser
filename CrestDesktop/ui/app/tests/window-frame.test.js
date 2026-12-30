import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

const doubles = { ResizeObserver: undefined, window: undefined };

let server;
let WindowFrameState;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ WindowFrameState } = await server.ssrLoadModule("/src/shell/WindowFrameState.ts"));
    for (const name of Object.keys(doubles)) doubles[name] = Object.getOwnPropertyDescriptor(globalThis, name);
    globalThis.window = new EventTarget();
    globalThis.ResizeObserver = class {
        constructor(report) {
            this.observe = () => report();
        }
        disconnect() {}
    };
});

after(async () => {
    for (const [name, known] of Object.entries(doubles)) {
        if (known) Object.defineProperty(globalThis, name, known);
        else delete globalThis[name];
    }
    await server?.close();
});

/** A window whose maximize buttons say where they are by name, and what the host last heard. */
function shellWindow() {
    const shell = { target: null, maximizeButtonBounds: async (bounds) => void (shell.target = bounds) };
    const draw = (name) => new WindowFrameState(() => shell).followMaximize({ getBoundingClientRect: () => name });
    return { shell, draw };
}

test("the window that opens beneath Setup keeps its maximize button once Setup goes", () => {
    const { shell, draw } = shellWindow();
    const setupGoes = draw("setup");
    const browserGoes = draw("browser");
    setupGoes();
    assert.equal(shell.target, "browser");
    browserGoes();
    assert.equal(shell.target, null);
});

test("Setup opened over a window hands the maximize button back", () => {
    const { shell, draw } = shellWindow();
    draw("browser");
    const setupGoes = draw("setup");
    assert.equal(shell.target, "setup");
    setupGoes();
    assert.equal(shell.target, "browser");
});
