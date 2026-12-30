<script lang="ts">
    import ReloadButton from "../../ReloadButton.svelte";
    import type { LayoutButtonProps } from "../LayoutButtonProps";

    /** Reload, or Stop while the page loads. */
    let { pieces }: LayoutButtonProps = $props();
</script>

<ReloadButton model={pieces.navigation} keysActHere={pieces.keysActHere} />
