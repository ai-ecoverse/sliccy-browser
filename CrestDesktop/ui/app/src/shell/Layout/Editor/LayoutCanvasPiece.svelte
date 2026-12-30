<script lang="ts">
    import type { LayoutPiece, StandingPiece } from "@crest/contracts";

    import SymbolIcon from "../../../SymbolIcon.svelte";
    import PlaceFace from "./Faces/PlaceFace.svelte";
    import { LayoutEditorMetrics } from "./LayoutEditorMetrics";
    import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
    import { LayoutEditorText } from "./LayoutEditorText";
    import { LayoutFaceRoom } from "./LayoutFaceRoom";
    import { LayoutLift } from "./LayoutLift";
    import LayoutPieceFace from "./LayoutPieceFace.svelte";
    import LayoutPieceSizing from "./LayoutPieceSizing.svelte";
    import { LayoutPlateCorners } from "./LayoutPlateCorners";

    /**
     * A piece where the layout stands it, as the Mac's
     * `BrowserLayoutEditorCell`: pressed it picks, dragged it is carried. A
     * group's buttons, and those an address field holds, do the same one by
     * one, and the group itself moves by its grip.
     */
    let { editor, piece, stood }: { editor: LayoutEditorSession; piece: LayoutPiece; stood: StandingPiece } = $props();

    const cells = $derived(piece.actions?.cells ?? []);
    const isGroup = $derived(cells.length > 1);
    const isPicked = $derived(editor.selected?.piece.id === piece.id);
    const isCarried = $derived(editor.carry.piece?.id === piece.id);
    const grip = $derived(editor.standing?.grips.find((candidate) => candidate.pieceId === piece.id));
    const { badge, badgeReach } = LayoutEditorMetrics;
    const isAtRest = $derived(!editor.isHolding && editor.takesChanges);
    const inset = LayoutEditorMetrics.plateInset;
    const { frame } = $derived(stood);
    const name = $derived(LayoutEditorText.name(piece));
    const corners = $derived(new LayoutPlateCorners(piece.kind, stood.form, editor.session.appearance.current));

    let windowWidth = $state(0);
</script>

<svelte:window bind:innerWidth={windowWidth} />

{#snippet button(
    id: string,
    title: string,
    symbol: string | null,
    place: StandingPiece["frame"],
    lift: () => LayoutLift,
)}
    <button
        type="button"
        class={["layout-editor-button", isPicked && editor.button === id && "picked", piece.holds && "held"]}
        tabindex="-1"
        aria-label={title}
        aria-pressed={isPicked && editor.button === id}
        style:left="{place.x}px"
        style:top="{place.y}px"
        style:width="{place.width}px"
        style:height="{place.height}px"
        onpointerdown={(event) => editor.carry.press(event, lift())}
        onclick={(event) => editor.carry.click(event, id)}
        oncontextmenu={(event) => editor.menus.openPiece(event, piece, stood, id)}
    >
        {#if symbol}<SymbolIcon name={symbol} size={16} />{:else}<PlaceFace symbol="plus" />{/if}
    </button>
{/snippet}

<div class={["layout-editor-piece", isCarried && "carried", isPicked && "picked"]} data-layout-piece={piece.kind.name}>
    <button
        type="button"
        class={["layout-editor-plate", isPicked && !editor.button && "picked", isGroup && "group", stood.form.name]}
        tabindex="-1"
        aria-label={name}
        aria-pressed={isPicked}
        style:border-radius="{corners.radius}px"
        style:left="{frame.x + inset}px"
        style:top="{frame.y + inset}px"
        style:width="{Math.max(0, frame.width - 2 * inset)}px"
        style:height="{Math.max(0, frame.height - 2 * inset)}px"
        onpointerdown={(event) => editor.carry.press(event, LayoutLift.placed(piece, frame))}
        onclick={(event) => editor.carry.click(event, piece.id)}
        oncontextmenu={(event) => editor.menus.openPiece(event, piece, stood, null)}
    >
        {#if !isGroup}
            <LayoutPieceFace {piece} form={stood.form} room={LayoutFaceRoom.of(stood)} contents={editor.contents} />
        {/if}
    </button>
    {#if isGroup}
        {#each stood.buttons as place (place.cellId)}
            {@const cell = cells.find((candidate) => candidate.id === place.cellId)}
            {#if cell}
                {@render button(
                    cell.id,
                    cell.command ? LayoutEditorText.action(cell.command) : name,
                    cell.command && editor.contents.symbol(cell.command),
                    place.frame,
                    () => LayoutLift.grouped(cell, place.frame),
                )}
            {/if}
        {/each}
    {:else if piece.holds}
        {#each stood.buttons as place (place.cellId)}
            {@const held = piece.holds.find((candidate) => candidate.id === place.cellId)}
            {#if held}
                {@render button(
                    held.id,
                    LayoutEditorText.action(held.command),
                    editor.contents.symbol(held.command),
                    place.frame,
                    () => LayoutLift.held(held, place.frame),
                )}
            {/if}
        {/each}
    {/if}
    {#if grip && isAtRest}
        <button
            type="button"
            class="layout-editor-group-grip"
            tabindex="-1"
            aria-label="Move Group"
            style:left="{grip.hitFrame.x}px"
            style:top="{grip.hitFrame.y}px"
            style:width="{grip.hitFrame.width}px"
            style:height="{grip.hitFrame.height}px"
            onpointerdown={(event) => editor.carry.press(event, LayoutLift.placed(piece, frame))}
            onclick={(event) => editor.carry.click(event, piece.id)}
        >
            <i
                style:left="{grip.frame.x - grip.hitFrame.x}px"
                style:top="{grip.frame.y - grip.hitFrame.y}px"
                style:width="{grip.frame.width}px"
                style:height="{grip.frame.height}px"
            ></i>
        </button>
    {/if}
    {#if isAtRest && !piece.kind.isRequired}
        <button
            type="button"
            class="layout-editor-badge"
            tabindex="-1"
            aria-label="Remove {name}"
            style:left="{Math.min(frame.x + frame.width + badgeReach - badge, windowWidth - badge - 1)}px"
            style:top="{Math.max(1, frame.y - badgeReach)}px"
            onclick={() => void editor.remove(piece)}
        >
            <SymbolIcon name="minus" size={10} strokeWidth={3.5} />
        </button>
    {/if}
    {#if isPicked && !editor.button && !editor.carry.isLifted && editor.takesChanges}
        <LayoutPieceSizing {editor} {piece} {stood} {corners} />
    {/if}
</div>
