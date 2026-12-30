<script lang="ts">
    import HistoryStepButton from "../../HistoryStepButton.svelte";
    import { NavigationHistoryControl } from "../../NavigationHistoryControl";
    import type { LayoutButtonProps } from "../LayoutButtonProps";

    /** Back or Forward. */
    let { command, pieces }: LayoutButtonProps = $props();

    const control = $derived(NavigationHistoryControl.all.find((step) => step.command === command));
</script>

{#if control}
    <HistoryStepButton model={pieces.navigation} {control} keysActHere={pieces.keysActHere} />
{/if}
