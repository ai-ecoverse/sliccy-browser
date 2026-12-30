<script lang="ts">
    import type { LayoutFrame } from "@crest/contracts";

    import { Button, Segmented } from "../../../settings/controls";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import ChromeButton from "../../ChromeButton.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import LayoutSettingsColumn from "./LayoutSettingsColumn.svelte";
    import LayoutTrayCatalog from "./LayoutTrayCatalog.svelte";
    import { LayoutTrayModel } from "./LayoutTrayModel.svelte";

    /**
     * The editor's controls in the page's place, as the Mac's
     * `BrowserLayoutEditorTray`: Undo, Redo, the default layout and Done over
     * what the layout can be given, beside the settings of what is picked.
     */
    let { editor, frame }: { editor: LayoutEditorSession; frame: LayoutFrame } = $props();
    const model = new LayoutTrayModel(
        () => editor,
        () => frame.width,
    );
</script>

<section
    class={["layout-tray", model.isAimed && "aimed", model.takesTurns && "narrow"]}
    style:left="{frame.x}px"
    style:top="{frame.y}px"
    style:width="{frame.width}px"
    style:height="{frame.height}px"
>
    <header class="layout-tray-header">
        <h2>{LayoutEditorText.title}</h2>
        {#if editor.confirmsReset}
            <span class="layout-tray-question">{LayoutEditorText.resetQuestion}</span>
            <Button classes="crest-capsule-button secondary" onClick={() => (editor.confirmsReset = false)}>
                {LayoutEditorText.cancel}
            </Button>
            <Button classes="crest-capsule-button danger" onClick={() => editor.reset()}>
                {LayoutEditorText.reset}
            </Button>
        {:else}
            <ChromeButton
                symbol="arrow.uturn.backward"
                label={LayoutEditorText.undo}
                disabled={!editor.history.canUndo || !editor.takesChanges}
                onClick={() => editor.undo()}
            />
            <ChromeButton
                symbol="arrow.uturn.forward"
                label={LayoutEditorText.redo}
                disabled={!editor.history.canRedo || !editor.takesChanges}
                onClick={() => editor.redo()}
            />
            <Button
                classes="crest-capsule-button secondary layout-tray-reset"
                label={LayoutEditorText.defaultLayout}
                disabled={!editor.history.canReset || !editor.takesChanges}
                onClick={() => (editor.confirmsReset = true)}
            >
                <span>{LayoutEditorText.defaultLayout}</span>
                <SymbolIcon name="arrow.counterclockwise" size={16} />
            </Button>
        {/if}
        <Button classes="crest-capsule-button primary" onClick={() => editor.done()}>{LayoutEditorText.done}</Button>
    </header>
    {#if !editor.takesChanges}
        <p class="layout-tray-closed">
            {editor.shown?.isReadOnly ? LayoutEditorText.outdated : LayoutEditorText.exhausted}
        </p>
    {:else}
        {#if model.takesTurns}
            <Segmented
                value={model.showsSettings}
                choices={model.turns}
                label={LayoutEditorText.title}
                onChange={(shows) => model.turn(shows)}
            />
        {/if}
        <div class="layout-tray-columns">
            {#if !model.takesTurns || !model.showsSettings}
                <!-- Its empty room is the canvas's, whose click lets go of what is picked. -->
                <div class="layout-tray-catalog" role="presentation" onclick={(event) => model.clickRoom(event)}>
                    <LayoutTrayCatalog {editor} {model} />
                </div>
            {/if}
            {#if !model.takesTurns || model.showsSettings}
                <div class="layout-tray-settings"><LayoutSettingsColumn {editor} /></div>
            {/if}
        </div>
    {/if}
</section>
