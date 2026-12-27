import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

let server;
let CoreRejection;
let answer;
let asked;
let frames;
let place;

before(async () => {
    server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    ({ CoreRejection } = await server.ssrLoadModule("@crest/core-client"));
});

after(async () => {
    delete globalThis.requestAnimationFrame;
    await server?.close();
});

const settled = () => new Promise((resolve) => setImmediate(resolve));
const passFrame = () => frames.splice(0).forEach((frame) => frame());
const ask = (at) => {
    place = at;
    answer.ask();
};
const reply = async (index, value) => {
    asked[index].resolve(value);
    await settled();
};
const places = () => asked.map(({ question }) => question);

beforeEach(async () => {
    const { FrameAnswer } = await server.ssrLoadModule("/src/core/FrameAnswer.svelte.ts");
    asked = [];
    frames = [];
    globalThis.requestAnimationFrame = (frame) => frames.push(frame);
    const query = (question) => {
        const reply = Promise.withResolvers();
        asked.push({ question, ...reply });
        return reply.promise;
    };
    answer = new FrameAnswer({ core: { query } }, () => place);
});

test("one question is out at a time, at most one goes each frame, and only the newest waits", async () => {
    ask("a");
    ask("b");
    passFrame();
    assert.deepEqual(places(), ["a"]);
    ask("c");
    await reply(0, "A");
    assert.equal(answer.current, "A");
    assert.deepEqual(places(), ["a", "c"]);
    ask("d");
    await reply(1, "C");
    assert.deepEqual(places(), ["a", "c"]);
    passFrame();
    assert.deepEqual(places(), ["a", "c", "d"]);
});

test("the final answer is the one to the last question, or none when the core refused it", async () => {
    ask("a");
    ask("b");
    const final = answer.final();
    await reply(0, "A");
    passFrame();
    await reply(1, "B");
    assert.equal(await final, "B");
    assert.equal(await answer.final(), "B");
    passFrame();
    ask("c");
    asked[2].reject(new CoreRejection({ $kind: "TabUnavailable" }));
    assert.equal(await answer.final(), null);
    assert.equal(answer.current, "B");
    assert.equal(answer.refusal.$kind, "TabUnavailable");
});

test("a final answer waits 1,200 ms at most, and one that comes later changes nothing", async (context) => {
    context.mock.timers.enable({ apis: ["setTimeout"] });
    ask("a");
    let final;
    void answer.final().then((value) => (final = value));
    context.mock.timers.tick(1199);
    await settled();
    assert.equal(final, undefined);
    context.mock.timers.tick(1);
    await settled();
    assert.equal(final, null);
    await reply(0, "A");
    assert.equal(answer.current, null);
});

test("ending leaves a late answer out of the next drag", async () => {
    ask("a");
    const final = answer.final();
    answer.end();
    assert.equal(await final, null);
    passFrame();
    ask("b");
    await reply(0, "A");
    assert.equal(answer.current, null);
    await reply(1, "B");
    assert.equal(answer.current, "B");
});
