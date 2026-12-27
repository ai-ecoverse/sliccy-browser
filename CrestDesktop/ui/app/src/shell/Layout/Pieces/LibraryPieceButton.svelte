<script lang="ts">
    import LibraryButton from "../../../utilities/Library/LibraryButton.svelte";
    import type { LayoutButtonProps } from "../LayoutButtonProps";

    /** The Library, on whose button new files pile. */
    let { pieces }: LayoutButtonProps = $props();
</script>

<LibraryButton presentation={pieces.utilities} menus={pieces.menus} corner={pieces.corner} />
