<script lang="ts">
    import { SpaceCrestIcon } from "../../spaces/SpaceIdentity";
    import { Segmented } from "../controls";
    import type { SpaceAppearanceModel } from "../SpaceAppearance/SpaceAppearanceModel.svelte";
    import ChoiceTile from "./ChoiceTile.svelte";
    import CrestEmblem from "./CrestEmblem.svelte";
    import { CrestStudioModel } from "./CrestStudioModel.svelte";

    /**
     * The Crest section under More Customization, for a crest icon: the
     * Mac's step bar, Shape, Field, Band, Emblem, Border and Finish, over the
     * step's gallery of crests wearing each choice, as the core paints them,
     * or for Emblem its source and arrangement (`CrestStudioModel`).
     */
    let { editor }: { editor: SpaceAppearanceModel } = $props();

    const studio = $derived(editor.studio);
</script>

<section class="settings-group" aria-label="Crest">
    <div class="settings-group-header forge-step-header">
        <h3>Crest</h3>
        <div data-testid="space-forge-steps">
            <Segmented
                label="Crest Studio step"
                value={studio.step}
                choices={studio.steps}
                onChange={(step) => studio.open(step)}
            />
        </div>
    </div>
    <div class="settings-card">
        {#if studio.showsEmblem}
            <CrestEmblem {editor} {studio} />
        {:else}
            <div class="forge-gallery" data-testid="space-forge-gallery">
                {#each studio.tiles as tile (tile.name)}
                    <ChoiceTile title={tile.title} selected={tile.isWorn} onChoose={() => studio.choose(tile.edit)}>
                        <SpaceCrestIcon
                            branding={tile.preview.look}
                            paint={tile.preview.paint}
                            size={CrestStudioModel.tileCrest}
                        />
                    </ChoiceTile>
                {/each}
            </div>
        {/if}
    </div>
</section>
