<script lang="ts">
    import type { ShellTransport } from "@crest/core-client";

    import WindowControls from "./WindowControls.svelte";

    /**
     * The title bar of a window that draws no layout: the strip across the top
     * moves the window and ends in the window's buttons at the top right, flush
     * with the corner as every Windows window's are.
     */
    let { shell }: { shell: ShellTransport } = $props();
</script>

<header class="title-bar">
    <span class="title-bar-drag"></span>
    <WindowControls {shell} />
</header>
