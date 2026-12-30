<script lang="ts">
    import type { CarryOnTab } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import SymbolIcon from "../../SymbolIcon.svelte";

    /**
     * What a lift over a tab's row may make with that tab, side by side across
     * the row or, floated out of a narrow one, one under another, as the Mac draws it: a split with the lifted tab before or after
     * it, or a folder of both. The part under the pointer is lit.
     */
    let { drop }: { drop: CarryOnTab } = $props();
</script>

<span class={["drop-parts", drop.floating && "stacked"]} aria-hidden="true">
    {#each drop.parts as part, index (index)}
        <span class={["drop-part", index === drop.lit && "lit"]}>
            {#if part.makesFolder}
                <SymbolIcon name="folder.badge.plus" role={glyphs.row} />
            {:else}
                <span class="drop-panes">
                    {#each { length: part.slots }, slot (slot)}
                        <span class={["drop-pane", slot === part.carriedSlot && "carried"]}></span>
                    {/each}
                </span>
            {/if}
        </span>
    {/each}
</span>
