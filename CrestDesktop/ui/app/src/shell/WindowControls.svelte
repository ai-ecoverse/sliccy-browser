<script lang="ts">
    import type { ShellTransport } from "@crest/core-client";

    import { WindowFrameState } from "./WindowFrameState";

    /**
     * The window's minimize, maximize and close buttons, which the interface
     * draws since the title bar is the interface's; a full-screen window has none.
     * As a system's own caption buttons, a press leaves the keyboard where it is,
     * so typing goes on in a window that stays open.
     */
    let {
        shell,
        onClose,
        disablesClose = false,
        height,
        concealed = false,
    }: {
        shell: ShellTransport;
        onClose?: () => void;
        disablesClose?: boolean;
        /** How tall the buttons stand, or as tall as their bar where nothing says. */
        height?: number;
        /** Whether the buttons are off the window with a bar that hides, where Windows must not find them. */
        concealed?: boolean;
    } = $props();

    const controls = new WindowFrameState(() => shell);
</script>

{#if !controls.frame.fullscreen}
    <div
        class={[
            "window-controls",
            !controls.frame.active && "inactive",
            controls.frame.maximizeHovered && "maximize-hovered",
        ]}
        style:height={height ? `${height}px` : null}
        onmousedown={(event) => event.preventDefault()}
        role="presentation"
    >
        <button
            class="window-control"
            aria-label={controls.minimizeLabel}
            title={controls.minimizeLabel}
            onclick={() => controls.minimize()}
        >
            {WindowFrameState.glyphs.minimize}
        </button>
        <button
            class="window-control maximize"
            {@attach (button) => (concealed ? undefined : controls.followMaximize(button))}
            aria-label={controls.maximizeAriaLabel}
            title={controls.maximizeTitle}
            onclick={() => controls.maximize()}
        >
            {controls.maximizeGlyph}
        </button>
        <button
            class="window-control close"
            aria-label={controls.closeLabel}
            title={controls.closeLabel}
            disabled={disablesClose}
            onclick={onClose ?? (() => controls.requestClose())}
        >
            {WindowFrameState.glyphs.close}
        </button>
    </div>
{/if}
