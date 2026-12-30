<script lang="ts">
    import type { BrowserCommand, LayoutActionSection } from "@crest/contracts";

    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import { ChromeButtonPress } from "../../../ChromeButtonPress";
    import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";

    /** A button that opens the actions of `sections` as a menu, each section's beside its own row, and hands on the one chosen. */
    let {
        editor,
        title,
        sections,
        onChoose,
    }: {
        editor: LayoutEditorSession;
        title: string;
        sections: readonly LayoutActionSection[];
        onChoose: (command: BrowserCommand) => void;
    } = $props();
</script>

<button
    type="button"
    class="layout-setting-add"
    aria-haspopup="menu"
    disabled={sections.length === 0}
    onclick={(event) => editor.menus.openActions(event.currentTarget, sections, onChoose)}
    {@attach ChromeButtonPress.surface}
>
    <SymbolIcon name="plus" size={15} />
    {title}
    <SymbolIcon name="chevron.down" size={11} strokeWidth={2.5} />
</button>
