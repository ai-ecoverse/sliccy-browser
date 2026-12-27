import { untrack } from "svelte";

import {
    type CrestCharge,
    CrestLayer,
    type CrestStudioStep,
    EditSpaceLook,
    FollowSpaceColorsEdit,
    IconStyleEdit,
    type LookChoices,
    LookNumberEdit,
    SetSpaceBranding,
    SetSpaceIdentity,
    ShuffleEdit,
    SpaceBannerPattern,
    type SpaceBranding,
    SpaceIconStyle,
    type SpaceLookEdit,
    type SpacePaint,
    type SpaceState,
    type SpaceTextColorMode,
    SpaceWell,
    TextColorEdit,
} from "@crest/contracts";

import type { PreparedAnswer } from "../../core/PreparedAnswer";
import type { Session } from "../../Session";
import { CrestStudioModel } from "../CrestStudio/CrestStudioModel.svelte";
import { CrestLayerFill } from "./CrestLayerFill";
import type { EditedFill } from "./EditedFill";
import { LookEditor } from "./LookEditor.svelte";
import { type LookNumbers, LookSlider } from "./LookSlider";
import { PacedSend } from "./PacedSend.svelte";
import { PatternTile } from "./PatternTile.svelte";
import { SpaceWellFill } from "./SpaceWellFill";

// #region Types

/** The fill whose color popover is open, under the swatch that opened it. */
export interface OpenedWell {
    readonly fill: EditedFill;
    readonly anchor: DOMRect;
    readonly element: HTMLElement;
}

// #endregion

/**
 * A Space's Appearance page, as the Mac's BrowserCrestForge edits its look:
 * every edit is a `SpaceLookEdit` the core makes for the Space
 * (`EditSpaceLook`), and the page draws the look and paint the core
 * publishes with the Space. A drag (a color popover's whole session, or a
 * slider's) hands the core its newest value at most once a frame, never more
 * than one at a time, and is one step to undo. While a slider moves, its thumb
 * and the stage's texture show its value at once, and the stage's strength and
 * fade follow with the paint the core publishes for it. The galleries draw the
 * look as it last stood still, so a drag never moves them. Undo is this page's
 * history of the looks before each step, put back whole (`SetSpaceBranding`),
 * as the Mac's forge keeps it.
 */
export class SpaceAppearanceModel extends LookEditor {
    // #region Static Variables

    /** BrowserCrestStudio's undo depth: the oldest look goes past it. */
    private static readonly historyLimit = 40;

    // #endregion

    // #region Variables

    /** The Background, Accent and Pattern wells the stage shows, and the Pattern well under the sidebar settings. */
    public readonly background: SpaceWellFill;
    public readonly accent: SpaceWellFill;
    public readonly pattern: SpaceWellFill;
    public readonly patternRow: SpaceWellFill;
    /** The crest's color layers, in the order their swatches show. */
    public readonly layers: readonly CrestLayerFill[];
    /** The sidebar pattern tiles, each wearing its pattern. */
    public readonly patternTiles: readonly PatternTile[];
    /** The crest's parts, step by step, under More Customization. */
    public readonly studio: CrestStudioModel;

    private readonly session: Session;
    private readonly spaceId: string;
    /** The Space as the page opened on it, which stands in for it if it leaves before the page does. */
    private readonly openingSpace: SpaceState;
    private readonly edits: PacedSend<SpaceLookEdit>;
    /** The look the page opened on, which Reset goes back to for a look with no starting house. */
    private readonly openingLook: SpaceBranding;
    /** The figure the look the page opened on bears, as the core says. */
    private readonly openingCharge: CrestCharge;
    private readonly space = $derived.by(() => this.spaceIn(this.session.coreVersion));
    /** What sliders dragged read, which `look` answers while they move and until the core holds their last values. */
    private held = $state.raw<Partial<LookNumbers> | null>(null);
    private readonly shown = $derived<SpaceBranding>(
        this.held ? { ...this.space.settings.look, ...this.held } : this.space.settings.look,
    );
    private history = $state.raw<readonly SpaceBranding[]>([]);
    /** The look as the drag running began, or null between drags. */
    private dragStart = $state.raw<SpaceBranding | null>(null);
    private still: SpaceBranding;
    private opened = $state.raw<OpenedWell | null>(null);

    /** Whether More Customization shows. */
    public showsMore = $state(false);

    public get look(): SpaceBranding {
        return this.shown;
    }

    public get paint(): SpacePaint {
        return this.space.settings.paint;
    }

    public get isSettled(): boolean {
        return this.edits.isSettled;
    }

    /** The look galleries draw their tiles from: as it stood before a drag, until the core holds what the drag made. */
    public get galleryLook(): SpaceBranding {
        return this.still;
    }

    /** The look each setting's reset goes back to: the house or scheme it started from, else the look the page opened on. */
    public get defaults(): SpaceBranding {
        return this.choices?.startingLook ?? this.openingLook;
    }

    /** The figure the defaults' crest bears, as the core says: the starting look's, else the opening look's. */
    public get defaultCharge(): CrestCharge {
        return this.choices?.startingCharge ?? this.openingCharge;
    }

    /** Whether the look's text differs from its starting look's, so its row offers a reset. */
    public get resetsText(): boolean {
        return this.look.textColorMode !== this.defaults.textColorMode;
    }

    public get canUndo(): boolean {
        return this.history.length > 0;
    }

    /** The wells the stage shows: Background and Accent, and Pattern while the sidebar draws a pattern. */
    public get stageWells(): readonly SpaceWellFill[] {
        return this.choices?.showsPattern
            ? [this.background, this.accent, this.pattern]
            : [this.background, this.accent];
    }

    /** Whether the stage shows the crest's layers: More Customization is open on a crest. */
    public get showsCrest(): boolean {
        return this.showsMore && this.look.iconStyle === SpaceIconStyle.layeredCrest;
    }

    /** Hands the open color popover's pending copy over at once, as the popover closes. */
    public readonly flushWell: { current: (() => void) | null } = { current: null };

    /** The color popover open now, or null. */
    public get openWell(): OpenedWell | null {
        return this.opened;
    }

    // #endregion

    // #region Constructors

    /**
     * The Appearance page of `space`, edited through `session`'s core, starting
     * from what the core answered for its look before the page showed
     * (`prepared`), if anything. Construct it while a component initializes.
     */
    public constructor(session: Session, space: SpaceState, prepared: PreparedAnswer<LookChoices> | null) {
        super(session, prepared);
        this.session = session;
        this.spaceId = space.id;
        this.openingSpace = space;
        this.edits = new PacedSend((edit) => this.sendEdit(edit));
        this.still = $state.raw(untrack(() => this.look));
        this.openingLook = untrack(() => this.look);
        this.openingCharge = untrack(() => this.paint.charge);
        this.background = new SpaceWellFill(this, SpaceWell.background, true);
        this.accent = new SpaceWellFill(this, SpaceWell.accent, false);
        this.pattern = new SpaceWellFill(this, SpaceWell.pattern, false);
        this.patternRow = new SpaceWellFill(this, SpaceWell.pattern, false);
        this.layers = CrestLayer.all.map((layer) => new CrestLayerFill(this, layer));
        this.patternTiles = SpaceBannerPattern.all.map((pattern) => new PatternTile(session, this, pattern));
        this.studio = new CrestStudioModel(session, this);
        $effect(() => this.rest(this.space.settings.look, this.dragStart === null && this.isSettled));
    }

    // #endregion

    // #region Actions - Editing

    public edit(edit: SpaceLookEdit): void {
        this.record(this.look);
        void this.sendEdit(edit).catch(() => undefined);
    }

    public editDragging(edit: SpaceLookEdit, control: object): void {
        this.dragStart ??= this.look;
        this.edits.push(edit, control);
    }

    public dragTexture(textureStrength: number): void {
        this.drag(LookSlider.texture, textureStrength);
    }

    /** Moves `slider` to `value`, a step of its drag: `look` holds it at once, and `paint` once the core has it. */
    public drag(slider: LookSlider, value: number): void {
        this.editDragging(LookNumberEdit({ number: slider.number, value }), slider);
        this.held = slider.holding(this.held, value);
    }

    /** Ends the drag running: its last value goes now, and the whole drag is one step to undo. */
    public endDrag(): void {
        this.edits.flush();
        if (this.dragStart) this.record(this.dragStart);
        this.dragStart = null;
    }

    /** Puts `slider` back where the look it started from has it. */
    public reset(slider: LookSlider): void {
        this.edit(LookNumberEdit({ number: slider.number, value: slider.value(this.defaults) }));
    }

    /** Colors the sidebar's text as `mode` does. */
    public chooseText(mode: SpaceTextColorMode): void {
        this.edit(TextColorEdit({ mode }));
    }

    /** A new crest and colors, as Shuffle makes them, from a random seed. */
    public shuffle(): void {
        this.edit(ShuffleEdit({ seed: Math.floor(Math.random() * 2 ** 31) }));
    }

    /** The crest wears the Space's colors again. */
    public followSpaceColors(): void {
        this.edit(FollowSpaceColorsEdit());
    }

    /** Puts back the look before the last step. */
    public undo(): void {
        const previous = this.history.at(-1);
        if (!previous) return;
        this.history = this.history.slice(0, -1);
        void this.sendLook(previous).catch(() => undefined);
    }

    /** A symbol or emoji for the Space's icon, which stops it drawing a crest. */
    public wear(symbol: string): void {
        const settings = this.space.settings;
        void this.core
            .send(
                SetSpaceIdentity({
                    workspaceId: this.session.workspaceId,
                    spaceId: this.spaceId,
                    name: settings.name,
                    symbol,
                    accent: settings.accent,
                }),
            )
            .catch(() => undefined);
        if (this.look.iconStyle !== SpaceIconStyle.simpleSymbol) {
            this.edit(IconStyleEdit({ style: SpaceIconStyle.simpleSymbol }));
        }
    }

    private record(look: SpaceBranding): void {
        this.history = [...this.history, look].slice(-SpaceAppearanceModel.historyLimit);
    }

    private sendEdit(lookEdit: SpaceLookEdit): Promise<unknown> {
        return this.core.send(
            EditSpaceLook({ workspaceId: this.session.workspaceId, spaceId: this.spaceId, lookEdit }),
        );
    }

    private sendLook(branding: SpaceBranding): Promise<unknown> {
        return this.core.send(
            SetSpaceBranding({ workspaceId: this.session.workspaceId, spaceId: this.spaceId, branding }),
        );
    }

    /** Once no drag runs and the core holds its last value, lets the sliders go and the galleries draw the look as it is. */
    private rest(look: SpaceBranding, isStill: boolean): void {
        if (!isStill) return;
        this.held = null;
        this.still = look;
    }

    // #endregion

    // #region Actions - Wells

    /** Opens `fill`'s color popover under `element`, or closes it when it is that swatch's. */
    public toggleWell(fill: EditedFill, element: HTMLElement): void {
        const wasOpen = this.opened?.element === element;
        this.closeWell();
        if (!wasOpen) this.opened = { fill, anchor: element.getBoundingClientRect(), element };
    }

    /** A crest layer's swatch: its popover where the crest draws the layer, else the step that adds it. */
    public pressLayer(layer: CrestLayerFill, element: HTMLElement): void {
        if (layer.isDrawn) return this.toggleWell(layer, element);
        const step = layer.enablingStep;
        if (step) this.openStep(step);
    }

    /** Closes the color popover open, ending its drag. */
    public closeWell(): void {
        if (!this.opened) return;
        this.flushWell.current?.();
        this.opened = null;
        this.endDrag();
    }

    /** Whether `fill`'s popover is the one open. */
    public isOpen(fill: EditedFill): boolean {
        return this.opened?.fill === fill;
    }

    /** Shows More Customization at `step`. */
    public openStep(step: CrestStudioStep): void {
        this.studio.open(step);
        this.showsMore = true;
    }

    /** Shows or hides More Customization. */
    public toggleMore(trigger: HTMLElement): void {
        this.closeWell();
        this.showsMore = !this.showsMore;
        const page = trigger.closest(".space-appearance");
        trigger.closest(".settings-scroll")?.scrollTo(0, 0);
        if (trigger === document.activeElement) {
            requestAnimationFrame(() => {
                const target = this.showsMore ? ".forge-back" : ".forge-more";
                page?.querySelector<HTMLElement>(target + ":not([inert] *)")?.focus();
            });
        }
    }

    // #endregion

    // #region Mutators

    /** The Space the page edits, as the read model holds it at `_version`, or as it opened while it leaves. */
    private spaceIn(_version: number): SpaceState {
        return this.session.core.state.space(this.session.workspaceId, this.spaceId) ?? this.openingSpace;
    }

    // #endregion
}
