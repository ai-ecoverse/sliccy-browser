<script lang="ts">
    import type { SettingsRow } from "@crest/contracts";

    import type { Session } from "../Session";
    import AppearanceCardsSurface from "./AppearanceCardsSurface.svelte";
    import type { LookAndFeelPreview } from "./LookAndFeelPreview.svelte";
    import { WindowLayoutCards } from "./WindowLayoutCards.svelte";

    /** The layouts the window starts from, one card for each (`SettingsSurface.windowLayout`). */
    let { row, session, preview }: { row: SettingsRow; session: Session; preview: LookAndFeelPreview } = $props();

    // svelte-ignore state_referenced_locally
    const cards = new WindowLayoutCards(session, preview);
</script>

<AppearanceCardsSurface {row} {cards} />
