import { untrack } from "svelte";

import {
    ArtworkEditorLabel,
    CrestArrangementOption,
    type CrestCharge,
    CrestChargeEdit,
    CrestChargeKind,
    type CrestChargeKindVisitor,
    CrestMonogramStyle,
    CrestPart,
    CrestPartEdit,
    type CrestPartTile,
    CrestStudioStep,
    type SpaceCrest,
    visitCrestChargeKind,
} from "@crest/contracts";

import type { Choice } from "../controls";
import type { SpaceAppearanceModel } from "../SpaceAppearance/SpaceAppearanceModel.svelte";
import { CrestEmblemSource } from "./CrestEmblemSource.svelte";
import { CrestHeraldicEmblemSource } from "./CrestHeraldicEmblemSource";
import type { CrestStudioModel } from "./CrestStudioModel.svelte";

// #region Types

type LetterInput = Event & { currentTarget: HTMLInputElement };

interface EmblemEmojiPopover {
    readonly step: CrestStudioStep;
    readonly anchor: DOMRect;
}

// #endregion

/** BrowserCrestStudioEmblem's active source, remembered source fields, and search and arrangement controls. */
export class CrestEmblemModel implements CrestChargeKindVisitor<CrestEmblemSource> {
    // #region Static Variables

    private static readonly firstEmblems = 12;

    /** The heraldic tile's crest size. */
    public static readonly crestSize = 52;
    /** The sources the core offers, in its order. */
    public static readonly sources = CrestChargeKind.all.map((kind) => ({ value: kind.name, label: kind.title }));
    /** The letter styles the core offers, in its order. */
    public static readonly letterStyles = CrestMonogramStyle.all.map((style) => ({ value: style, label: style.title }));

    // #endregion

    // #region Variables

    private readonly editor: SpaceAppearanceModel;
    private readonly studio: CrestStudioModel;
    private readonly heraldicSource: CrestEmblemSource;
    private readonly systemSource: CrestEmblemSource;
    private readonly emojiSource: CrestEmblemSource;
    private readonly monogramSource: CrestEmblemSource;
    private readonly noSource: CrestEmblemSource;
    private source: CrestEmblemSource;
    private showsAll: boolean;
    private picksEmoji: EmblemEmojiPopover | null;
    private readonly words: string;
    private readonly matching: readonly CrestPartTile[];
    private readonly charge: CrestCharge;
    private readonly key: string;

    /** The search field's current value. */
    public search: string;
    /** The heraldic tiles currently visible. */
    public readonly shown: readonly CrestPartTile[];
    /** The arrangement menu's current choices. */
    public readonly arrangements: readonly Choice<string>[];
    /** Where to show the emoji picker, when open. */
    public readonly emojiPopovers: readonly EmblemEmojiPopover[];

    /** The source menu's selected value. */
    public get sourceName(): string {
        return this.source.kind.name;
    }

    /** Whether the heraldic gallery is showing. */
    public get showsHeraldry(): boolean {
        return this.source === this.heraldicSource;
    }

    /** Whether the inline symbol picker is showing. */
    public get showsSymbols(): boolean {
        return this.source === this.systemSource;
    }

    /** Whether the emoji button is showing. */
    public get showsEmoji(): boolean {
        return this.source === this.emojiSource;
    }

    /** Whether the monogram fields are showing. */
    public get showsMonogram(): boolean {
        return this.source === this.monogramSource;
    }

    /** Whether the arrangement row is showing. */
    public get showsArrangement(): boolean {
        return this.source !== this.noSource;
    }

    /** Whether the gallery has any results. */
    public get hasEmblems(): boolean {
        return this.shown.length > 0;
    }

    /** Whether the unfiltered gallery can expand and collapse. */
    public get canExpand(): boolean {
        return !this.words && this.matching.length > CrestEmblemModel.firstEmblems;
    }

    /** The gallery expansion button's title. */
    public get expansionTitle(): string {
        return this.showsAll
            ? ArtworkEditorLabel.showFewerEmblems.text
            : ArtworkEditorLabel.browseAllEmblems.text.replace("%lld", String(this.matching.length));
    }

    /** Whether the current charge differs from the default charge. */
    public get canResetSource(): boolean {
        return this.key !== this.chargeKey(this.editor.defaultCharge);
    }

    /** Whether the current arrangement differs from the default arrangement. */
    public get canResetArrangement(): boolean {
        return this.crest.chargeLayout !== this.editor.defaults.crest.chargeLayout;
    }

    /** The menu value for the current arrangement. */
    public get arrangement(): string {
        return this.studio.tilesOf(CrestPart.arrangement).find((tile) => tile.isWorn)?.name ?? "";
    }

    /** The system symbol worn by the crest, when the current charge has one. */
    public get systemSymbol(): string {
        return this.sourceOf(this.charge) === this.systemSource ? (this.charge.text ?? "") : "";
    }

    /** The emoji last picked in its source. */
    public get emojiText(): string {
        return this.emojiSource.text ?? "";
    }

    /** The letters last entered, including while the field is empty. */
    public get letters(): string {
        return this.monogramSource.text ?? "";
    }

    /** The current monogram style. */
    public get letterStyle(): CrestMonogramStyle {
        return this.monogramSource.style ?? CrestMonogramStyle.serif;
    }

    private get crest(): SpaceCrest {
        return this.editor.look.crest;
    }

    // #endregion

    // #region Constructors

    /** Edits the crest in the Space editor that opened Studio. */
    public constructor(editor: SpaceAppearanceModel, studio: CrestStudioModel) {
        this.editor = editor;
        this.studio = studio;
        this.heraldicSource = new CrestHeraldicEmblemSource(editor);
        this.systemSource = new CrestEmblemSource(CrestChargeKind.system, { text: "sparkles", style: null });
        this.emojiSource = new CrestEmblemSource(CrestChargeKind.emoji, { text: "🦁", style: null });
        this.monogramSource = new CrestEmblemSource(CrestChargeKind.monogram, {
            text: "C",
            style: CrestMonogramStyle.serif,
        });
        this.noSource = new CrestEmblemSource(CrestChargeKind.none, { text: null, style: null });
        this.charge = $derived(editor.paint.charge);
        this.source = $state.raw(untrack(() => this.sourceOf(this.charge)));
        this.search = $state("");
        this.showsAll = $state(false);
        this.picksEmoji = $state.raw(null);
        this.words = $derived(this.search.trim().toLowerCase());
        this.matching = $derived(this.matchingEmblems());
        this.shown = $derived(
            this.words || this.showsAll ? this.matching : this.matching.slice(0, CrestEmblemModel.firstEmblems),
        );
        this.key = $derived(this.chargeKey(this.charge));
        this.arrangements = $derived(
            studio.tilesOf(CrestPart.arrangement).map(({ name, title }) => ({ value: name, label: title })),
        );
        this.emojiPopovers = $derived(this.picksEmoji ? [this.picksEmoji] : []);
        $effect(() => this.followCharge(this.key));
    }

    // #endregion

    // #region Actions - Sources

    /** The draft fields for the heraldic source. */
    public heraldic(): CrestEmblemSource {
        return this.heraldicSource;
    }

    /** The draft fields for the system symbol source. */
    public system(): CrestEmblemSource {
        return this.systemSource;
    }

    /** The draft fields for the emoji source. */
    public emoji(): CrestEmblemSource {
        return this.emojiSource;
    }

    /** The draft fields for the monogram source. */
    public monogram(): CrestEmblemSource {
        return this.monogramSource;
    }

    /** The charge that wears no emblem. */
    public none(): CrestEmblemSource {
        return this.noSource;
    }

    /** Selects and writes the source named in the menu. */
    public chooseSource(name: string): void {
        const kind = CrestChargeKind.named(name) ?? CrestChargeKind.none;
        this.source = visitCrestChargeKind(kind, this);
        this.writeCharge(this.source);
    }

    /** Restores the default crest's symbol and charge together. */
    public resetSource(): void {
        const { charge, symbol } = this.editor.defaults.crest;
        this.editor.edit(CrestChargeEdit({ charge, symbol }));
    }

    private sourceOf(charge: CrestCharge): CrestEmblemSource {
        return visitCrestChargeKind(charge.kind, this);
    }

    private followCharge(_key: string): void {
        untrack(() => {
            const charge = this.charge;
            const source = this.sourceOf(charge);
            if (source === this.noSource) return;
            this.source = source;
            source.restore(charge);
        });
    }

    private chargeKey(charge: CrestCharge): string {
        return `${charge.kind.name}|${charge.symbol?.name ?? ""}|${charge.text ?? ""}|${charge.style?.name ?? ""}`;
    }

    // #endregion

    // #region Actions - Gallery

    /** Toggles between the compact and expanded heraldic gallery. */
    public toggleGallery(): void {
        this.showsAll = !this.showsAll;
    }

    private matchingEmblems(): readonly CrestPartTile[] {
        const emblems = this.studio.tilesOf(CrestPart.emblem);
        return this.words ? emblems.filter(({ title }) => title.toLowerCase().includes(this.words)) : emblems;
    }

    // #endregion

    // #region Actions - Artwork

    /** Gives the crest the system symbol picked inline. */
    public pickSymbol(name: string): void {
        this.systemSource.text = name;
        this.writeCharge(this.systemSource);
    }

    /** Opens the emoji picker at its button. */
    public openEmoji(event: MouseEvent & { currentTarget: HTMLButtonElement }): void {
        this.picksEmoji = { step: CrestStudioStep.emblem, anchor: event.currentTarget.getBoundingClientRect() };
    }

    /** Closes the emoji picker. */
    public closeEmoji(): void {
        this.picksEmoji = null;
    }

    /** Gives the crest the chosen emoji and closes the picker. */
    public pickEmoji(emoji: string): void {
        this.emojiSource.text = emoji;
        this.writeCharge(this.emojiSource);
        this.closeEmoji();
    }

    /** Remembers a monogram edit and writes it when it contains letters. */
    public typeLetters(event: LetterInput): void {
        const text = event.currentTarget.value;
        this.monogramSource.text = text;
        if (text.trim()) this.writeCharge(this.monogramSource);
    }

    /** Changes the monogram's letter style. */
    public chooseStyle(style: CrestMonogramStyle): void {
        this.monogramSource.style = style;
        this.writeCharge(this.monogramSource);
    }

    // #endregion

    // #region Actions - Arrangement

    /** Gives the crest the arrangement of that name, if the core offers it. */
    public chooseArrangement(name: string): void {
        const tile = this.studio.tilesOf(CrestPart.arrangement).find((each) => each.name === name);
        if (tile) this.studio.choose(tile.edit);
    }

    /** Restores the default charge layout. */
    public resetArrangement(): void {
        const arrangement = this.editor.defaults.crest.chargeLayout;
        this.editor.edit(CrestPartEdit({ option: CrestArrangementOption({ arrangement }) }));
    }

    private writeCharge(source: CrestEmblemSource): void {
        this.editor.edit(CrestChargeEdit({ charge: source.charge(), symbol: null }));
    }

    // #endregion
}
