<script lang="ts">
    import { glyphs } from "@crest/design";

    import ChromeButton from "../../ChromeButton.svelte";
    import type { LayoutButtonProps } from "../LayoutButtonProps";

    /** A glyph that runs its command. */
    let { command, pieces }: LayoutButtonProps = $props();
</script>

<ChromeButton
    symbol={pieces.symbol(command)}
    label={pieces.title(command)}
    {command}
    role={glyphs.toolbar}
    className="layout-button"
    disabled={!pieces.canRun(command)}
    onClick={() => pieces.run(command)}
/>
