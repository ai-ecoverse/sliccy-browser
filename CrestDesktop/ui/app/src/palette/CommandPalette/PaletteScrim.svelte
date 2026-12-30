<script lang="ts">
    import { ScrimOpening } from "./ScrimOpening";

    /**
     * What a press outside the palette lands on, which puts it away: the scrim that dims the window behind a palette
     * centered over it. Around one that stands at an address field it is unseen, and open over the page.
     */
    let {
        scrim = $bindable(),
        opensOverPages,
        dismiss,
    }: {
        scrim?: HTMLDivElement;
        opensOverPages: boolean;
        dismiss: () => void;
    } = $props();
</script>

<div class="palette-scrim-area" {@attach opensOverPages && ScrimOpening.over(() => dismiss())}>
    <!-- svelte-ignore a11y_no_static_element_interactions -->
    <div bind:this={scrim} class="palette-scrim" onmousedown={() => dismiss()}></div>
</div>
