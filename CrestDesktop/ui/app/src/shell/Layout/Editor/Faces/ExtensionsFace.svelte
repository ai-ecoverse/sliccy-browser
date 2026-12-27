<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import { ActionArtwork } from "../../../ExtensionActions";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** The extensions the Space pins, or the mark of one where it pins none. */
    let { form, contents }: LayoutFaceProps = $props();
</script>

<span class={["layout-face-line", "wraps", form.isRail && "down"]}>
    {#each contents.extensions as action (action.id)}
        <span class="layout-face-cell"><ActionArtwork {action} size={16} /></span>
    {:else}
        <span class="layout-face-cell"><SymbolIcon name="puzzlepiece.extension" size={16} /></span>
    {/each}
</span>
