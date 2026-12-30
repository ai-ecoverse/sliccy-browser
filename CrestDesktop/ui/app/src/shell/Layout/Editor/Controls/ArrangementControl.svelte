<script lang="ts">
    import { type LayoutArrangementControl, SplitLayoutActions } from "@crest/contracts";

    import type { LayoutControlProps } from "./LayoutControlProps";
    import LayoutSettingSection from "./LayoutSettingSection.svelte";

    /** How a group's buttons share its room, each way pictured as the core places them. */
    let { setting, control, piece, editor }: LayoutControlProps<LayoutArrangementControl> = $props();
</script>

<LayoutSettingSection title={setting.title} note={setting.note}>
    {#if control.offers.length > 0}
        <div class="layout-splits">
            {#each control.offers as { split, cells, isCurrent } (split.name)}
                <button
                    type="button"
                    class={["layout-split layout-material", isCurrent && "chosen"]}
                    aria-pressed={isCurrent}
                    onclick={() => void editor.change(SplitLayoutActions({ id: piece.id, split }))}
                >
                    <span class="layout-split-picture">
                        {#each cells as cell, index (index)}
                            <i
                                style:left="{cell.x * 100}%"
                                style:top="{cell.y * 100}%"
                                style:width="{cell.width * 100}%"
                                style:height="{cell.height * 100}%"
                            ></i>
                        {/each}
                    </span>
                    {split.title}
                </button>
            {/each}
        </div>
    {/if}
</LayoutSettingSection>
