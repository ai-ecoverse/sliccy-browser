<script lang="ts">
    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /** Room that pushes the pieces beside it apart, seen only while the layout is edited, with the way it grows. */
    let { form }: LayoutFaceProps = $props();
</script>

<span class="layout-face-room">
    <SymbolIcon name={form.isAcross ? "arrow.left.and.right" : "arrow.up.and.down"} size={12} strokeWidth={2.25} />
</span>
