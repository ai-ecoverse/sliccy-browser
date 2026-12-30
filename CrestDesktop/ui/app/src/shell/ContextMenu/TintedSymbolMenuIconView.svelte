<script lang="ts">
    import type { FolderMenuIcon, TintedSymbolMenuIcon } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { BrandColorStyle } from "../../appearance/BrandColorStyle";
    import SymbolIcon from "../../SymbolIcon.svelte";

    /** A menu row's SF Symbol in a colour of its own, as a folder's or group's row wears its colour. */
    let { icon }: { icon: TintedSymbolMenuIcon | FolderMenuIcon } = $props();

    const tint = $derived(BrandColorStyle.css(icon.tint));
</script>

<span class="context-menu-tinted" style:color={tint}>
    <SymbolIcon name={icon.symbol} role={glyphs.menu} />
</span>
