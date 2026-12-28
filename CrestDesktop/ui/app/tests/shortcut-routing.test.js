import assert from "node:assert/strict";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { createServer } from "vite";

test("a command's other chords carry its preference and leave the table with it", async (context) => {
    const server = await createServer({
        root: fileURLToPath(new URL("../", import.meta.url)),
        server: { middlewareMode: true, watch: null, ws: false },
    });
    context.after(() => server.close());
    const { WindowShortcuts } = await server.ssrLoadModule("/src/shell/WindowShortcuts.svelte.ts");
    const { BrowserCommand, DevicePlatform, ShortcutPreference } = await server.ssrLoadModule("@crest/contracts");

    for (const [command, keypad] of [
        [BrowserCommand.zoomIn, 0x6b],
        [BrowserCommand.zoomOut, 0x6d],
        [BrowserCommand.actualSize, 0x60],
    ]) {
        const onWindows = (shortcuts) => shortcuts.filter((shortcut) => shortcut.platform === DevicePlatform.windows);
        const [{ keys }] = onWindows(command.defaultShortcuts);
        const binding = {
            command,
            keys,
            alternates: onWindows(command.alternateShortcuts).map((shortcut) => ({ keys: shortcut.keys, caps: [] })),
            preference: ShortcutPreference.preferCrest,
            yieldsToTextEditing: false,
        };
        const alternate = WindowShortcuts.commandBindings([binding]).find((chord) => chord.key === keypad);
        assert.equal(alternate?.command, command.name);
        assert.equal(alternate?.control, true);
        assert.equal(alternate?.shift, false);
        assert.equal(alternate?.beforePage, true);
        assert.deepEqual(WindowShortcuts.commandBindings([binding], [command]), []);
    }
});
