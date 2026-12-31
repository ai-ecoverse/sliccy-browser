<script lang="ts">
    import { Presence } from "../animation/Presence";
    import { SheetModel } from "./prompts/PromptSheet/SheetModel.svelte";
    import type { SidebarDialog } from "./Sidebar/WindowSidebar.svelte";
    import SidebarRename from "./SidebarRename.svelte";

    /**
     * The sidebar's dialog over the page, renaming a tab, folder or split, its backdrop fading in as it comes
     * and out as it goes, however the window puts it away; another question
     * asked meanwhile takes its place on the same backdrop.
     */
    let {
        dialog,
        onDone,
    }: {
        dialog: SidebarDialog | null;
        onDone: () => void;
    } = $props();

    const shown = $derived(dialog ? [{ key: "sidebar-dialog", dialog }] : []);
</script>

{#each shown as entry (entry.key)}
    <!-- svelte-ignore a11y_no_static_element_interactions -->
    <div class="sheet-backdrop" onmousedown={(event) => SheetModel.keepKeyboard(event)}>
        <div class="sheet-scrim" transition:Presence.surface|global={SheetModel.backdrop}></div>
        <SidebarRename dialog={entry.dialog} {onDone} />
    </div>
{/each}
