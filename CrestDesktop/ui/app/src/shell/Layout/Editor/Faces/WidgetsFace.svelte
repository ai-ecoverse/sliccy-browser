<script lang="ts">
    import { LayoutForm } from "@crest/contracts";

    import SymbolIcon from "../../../../SymbolIcon.svelte";
    import { LayoutEditorText } from "../LayoutEditorText";
    import type { LayoutFaceProps } from "./LayoutFaceProps";

    /**
     * What the widget deck shows while something plays, dimmed, with a note
     * that it shows only then, as the Mac's `BrowserLayoutEditorWidgets`. A
     * field-tall deck says it in place of a picture.
     */
    let { piece, form, contents }: LayoutFaceProps = $props();

    const look = $derived(
        contents.session.appearance.current.widgetLook ?? contents.session.platform.standardWidgetLook,
    );
    const { artist, owner, title } = LayoutEditorText.widgetSample;
</script>

{#if form.isRail}
    <span class="layout-face-button"><SymbolIcon name={piece.kind.symbol} size={16} /></span>
{:else if form !== LayoutForm.column}
    <span class="layout-face-now-playing layout-material">
        <span class="layout-face-artwork"><SymbolIcon name="music.note" size={13} /></span>
        <span class="layout-face-text">{title}</span>
        <SymbolIcon name="pause.fill" size={13} />
    </span>
{:else if look.showsCards}
    <span class="layout-face-deck">
        <span class="layout-face-widget layout-material">
            <span class="layout-face-text">{owner}</span>
            <span class="layout-face-media">
                <span class="layout-face-artwork"><SymbolIcon name="music.note" size={16} /></span>
                <span class="layout-face-titles">
                    <span class="layout-face-text">{title}</span>
                    <span class="layout-face-text">{artist}</span>
                </span>
            </span>
            <span class="layout-face-transport">
                <SymbolIcon name="globe" size={14} />
                <span>
                    <SymbolIcon name="backward.fill" size={16} />
                    <i><SymbolIcon name="pause.fill" size={16} /></i>
                    <SymbolIcon name="forward.fill" size={16} />
                </span>
                <SymbolIcon name="speaker.wave.2.fill" size={16} />
            </span>
            <span class="layout-face-close"><SymbolIcon name="xmark" size={14} /></span>
        </span>
        <span class="layout-editor-chip">{LayoutEditorText.widgetNote}</span>
    </span>
{:else}
    <span class="layout-face-now-playing layout-material empty">
        <SymbolIcon name={piece.kind.symbol} size={14} />
        <span class="layout-face-text">{LayoutEditorText.widgetNote}</span>
    </span>
{/if}
