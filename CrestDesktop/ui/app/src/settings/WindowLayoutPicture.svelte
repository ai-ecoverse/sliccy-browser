<script lang="ts">
    import type { LayoutItem } from "@crest/contracts";

    import BannerLayers from "../shell/SpaceBanner/BannerLayers.svelte";
    import type { WindowLayoutCard } from "./WindowLayoutCards.svelte";
    import { type PicturedEdge, WindowLayoutDiagram } from "./WindowLayoutDiagram";

    /** A small window laid out as `card` would lay it out, in the shown Space's colors, as the Mac's `BrowserLayoutPresetDiagram`. */
    let { card }: { card: WindowLayoutCard } = $props();

    const diagram = $derived(new WindowLayoutDiagram(card.layout));
    const preview = $derived(card.preview);

    let width = $state(0);
    let height = $state(0);
</script>

{#snippet marks(items: readonly LayoutItem[])}
    {#each WindowLayoutDiagram.marks(items) as mark (mark.id)}
        <span class="layout-mark {mark.look.name}">
            {#each { length: mark.count } as _, index (index)}<i></i>{/each}
        </span>
    {/each}
{/snippet}

{#snippet side(edge: PicturedEdge)}
    <span class={["layout-picture-side", edge.hides && "hiding", edge.isRail && "rail"]} style:width={edge.share}>
        {#each edge.items as item, index (index)}
            <span class="layout-picture-line">{@render marks([item])}</span>
        {/each}
    </span>
{/snippet}

{#snippet bar(edge: PicturedEdge)}
    {#each edge.items as item, index (index)}
        <span class={["layout-picture-bar", edge.hides && "hiding"]}>{@render marks([item])}</span>
    {/each}
{/snippet}

<span
    class={["layout-picture", preview.classes]}
    class:hides-title-bar={diagram.hidesTitleBar}
    bind:clientWidth={width}
    bind:clientHeight={height}
>
    {#if width > 0}
        <BannerLayers branding={preview.paints.lookOf(preview.space)} paint={preview.bannerPaint} {width} {height} />
    {/if}
    {#if diagram.leading}{@render side(diagram.leading)}{/if}
    <span class="layout-picture-stage">
        {#if diagram.top}{@render bar(diagram.top)}{:else}<span class="layout-picture-bar"></span>{/if}
        <span class="layout-picture-page"></span>
        {#if diagram.bottom}{@render bar(diagram.bottom)}{/if}
    </span>
    {#if diagram.trailing}{@render side(diagram.trailing)}{/if}
    <span class="layout-picture-buttons"><i></i><i></i><i></i></span>
</span>
