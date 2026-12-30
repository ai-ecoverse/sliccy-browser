<script lang="ts">
    import type { SettingsRow } from "@crest/contracts";

    import AppearanceCardsSurface from "./AppearanceCardsSurface.svelte";
    import type { SpaceIconDisplayCards } from "./SpaceIconDisplayCards";

    /** How the Space switcher shows Spaces, one card for each way (`SettingsSurface.spaceIconDisplay`). */
    let { row, cards }: { row: SettingsRow; cards: SpaceIconDisplayCards } = $props();
</script>

<AppearanceCardsSurface {row} {cards} />
