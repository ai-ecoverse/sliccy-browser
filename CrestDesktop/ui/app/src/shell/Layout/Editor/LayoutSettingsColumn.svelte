<script lang="ts">
    import { LayoutCornerOwner } from "@crest/contracts";

    import { Button, Segmented } from "../../../settings/controls";
    import SymbolIcon from "../../../SymbolIcon.svelte";
    import ChromeButton from "../../ChromeButton.svelte";
    import { LayoutControlRegistry } from "./Controls/LayoutControlRegistry";
    import LayoutSettingSection from "./Controls/LayoutSettingSection.svelte";
    import LayoutSettingSwitch from "./Controls/LayoutSettingSwitch.svelte";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import { LayoutSettingsModel } from "./LayoutSettingsModel.svelte";

    /** The settings of what is picked, or of the whole layout, as the Mac's `BrowserLayoutEditorSettingsColumn`. */
    let { editor }: { editor: LayoutEditorSession } = $props();
    const model = new LayoutSettingsModel(() => editor);
</script>

{#snippet header(symbol: string, title: string, detail: string, goesBack = true)}
    <header class="layout-setting-header">
        {#if goesBack}
            <ChromeButton
                symbol="chevron.backward"
                label={LayoutEditorText.thisLayout}
                size={18}
                onClick={() => editor.letGo()}
            />
        {/if}
        <span class="layout-setting-symbol"><SymbolIcon name={symbol} size={20} /></span>
        <span class="layout-setting-title"><b>{title}</b><span>{detail}</span></span>
    </header>
{/snippet}

{#snippet fact(symbol: string, text: string)}
    <p class="layout-note layout-fact"><SymbolIcon name={symbol} size={14} /><span>{text}</span></p>
{/snippet}

{#if editor.selected}
    {@const { piece, holder } = editor.selected}
    {@const held = model.described?.pinsHeld}
    {@render header(
        piece.actions?.cells.length === 1 && piece.actions.cells[0]?.command
            ? editor.contents.symbol(piece.actions.cells[0].command)
            : model.symbol(piece),
        LayoutEditorText.name(piece),
        holder,
    )}
    <p class="layout-note">{piece.kind.summary}</p>
    {#each model.described?.rows ?? [] as { setting, control } (setting.name)}
        {@const Control = LayoutControlRegistry.of(control)}
        <Control {setting} {control} {piece} {editor} />
    {/each}
    {#if held || piece.kind.traits.length > 0}
        <LayoutSettingSection title="About">
            {#if held}
                {@render fact(
                    "pin",
                    `Holds ${LayoutEditorText.count(held.count, "pin")}.${held.holdsMoreLarger ? " Make it bigger to pin more." : ""}`,
                )}
            {/if}
            {#each piece.kind.traits as trait (trait.name)}{@render fact(trait.symbol, trait.title)}{/each}
        </LayoutSettingSection>
    {/if}
    {#if !piece.kind.isRequired}
        <div>
            <Button classes="crest-capsule-button danger" onClick={() => void editor.removeWhole()}>
                <SymbolIcon name="minus.circle" size={16} />
                {(piece.actions?.cells.length ?? 0) > 1 ? "Remove Group" : "Remove from Layout"}
            </Button>
        </div>
    {/if}
{:else if model.region}
    {@const region = model.region}
    {@const { edge } = region}
    {@const staysShown = model.staysShown(region)}
    {@render header(edge.symbol, edge.title, region.readout)}
    {#if edge.isSide}
        <LayoutSettingSection
            title="Width"
            note="Or drag its handle. Its columns follow the width; narrow enough, it becomes a rail."
        >
            <div class="layout-setting-stepper">
                <b>{region.readout}</b>
                <span>
                    <ChromeButton
                        symbol="chevron.up"
                        label="Wider"
                        size={12}
                        onClick={() => void editor.edges.step(edge, false)}
                    />
                    <ChromeButton
                        symbol="chevron.down"
                        label="Narrower"
                        size={12}
                        onClick={() => void editor.edges.step(edge, true)}
                    />
                </span>
            </div>
        </LayoutSettingSection>
        <LayoutSettingSection title="Edge">
            <Segmented
                value={edge}
                choices={LayoutSettingsModel.sides}
                label="Edge"
                onChange={(side) => model.chooseSide(region, side)}
            />
        </LayoutSettingSection>
    {:else if region.isTitleBar}
        <p class="layout-note">{LayoutEditorText.titleBarNote}</p>
    {:else}
        <LayoutSettingSection
            title="Rows"
            note={region.region.extent < LayoutSettingsModel.rows.length
                ? "Pieces past its end wrap onto a second row while the window is narrow."
                : "Pieces past its end fold into More."}
        >
            <Segmented
                value={region.region.extent}
                choices={LayoutSettingsModel.rows}
                label="Rows"
                onChange={(rows) => model.chooseRows(region, rows)}
            />
        </LayoutSettingSection>
    {/if}
    <LayoutSettingSwitch
        title={LayoutEditorText.hides}
        note={staysShown ? LayoutEditorText.keptShown : LayoutEditorText.hidesNote(edge)}
        isOn={region.region.autoHides}
        disabled={staysShown}
        onChange={(hides) => model.setHides(region, hides)}
    />
    {#if edge !== editor.sidebar}
        <LayoutSettingSwitch
            title={LayoutEditorText.hidesWithSidebar}
            note={model.sidebarNote(region)}
            isOn={region.region.hidesWithSidebar}
            disabled={staysShown || !editor.sidebar}
            onChange={(hides) => model.setHidesWithSidebar(region, hides)}
        />
    {/if}
{:else if model.corner}
    {@const placed = model.corner}
    {@const { corner, owner } = placed}
    {@render header(corner.symbol, corner.title, `Where the ${corner.side.title} meets the ${corner.bar.title}`)}
    <LayoutSettingSection
        title="Belongs To"
        note="Or drag its joint along the bar, down the side, or out toward the window’s corner."
    >
        <Segmented
            value={owner}
            choices={model.owners(placed, LayoutCornerOwner.all)}
            label="Belongs To"
            onChange={(next) => model.give(placed, next)}
        />
    </LayoutSettingSection>
{:else}
    {@render header(
        "rectangle.3.group",
        LayoutEditorText.thisLayout,
        editor.shown?.isCustomized ? "Arranged by you" : "The default layout",
        false,
    )}
    <LayoutSettingSection title="Spacing">
        <Segmented
            value={model.spacing}
            choices={LayoutSettingsModel.spacings}
            label="Spacing"
            onChange={(spacing) => model.chooseSpacing(spacing)}
        />
    </LayoutSettingSection>
    <LayoutSettingSection title="Corners">
        <Segmented
            value={model.radius}
            choices={LayoutSettingsModel.corners}
            label="Corners"
            onChange={(preset) => model.chooseCorners(preset)}
        />
    </LayoutSettingSection>
    <LayoutSettingSection
        title="Sides and Bars"
        note="Drag a component onto an edge of the window to open another side or a bar."
    >
        {#each editor.regions as region (region.edge.name)}
            <button
                type="button"
                class="layout-region-row layout-material"
                onclick={() => editor.pickRegion(region.edge)}
            >
                <SymbolIcon name={region.edge.symbol} size={16} />
                <b>{region.edge.title}</b>
                <span>{region.readout}</span>
                <SymbolIcon name="chevron.forward" size={12} />
            </button>
        {/each}
    </LayoutSettingSection>
    <hr />
    <p class="layout-note">Click a piece, a side or a bar to size it and change how it looks.</p>
{/if}
