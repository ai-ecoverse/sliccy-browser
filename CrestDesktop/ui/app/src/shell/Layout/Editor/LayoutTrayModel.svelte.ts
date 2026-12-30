import { untrack } from "svelte";

import {
    type BrowserCommand,
    type LayoutActionSection,
    LayoutPieceGroup,
    LayoutPieceKind,
    OfferLayoutActions,
} from "@crest/contracts";

import { CoreAnswer } from "../../../core/CoreAnswer.svelte";
import type { Choice } from "../../../settings/controls";
import { LookAndFeelPreview } from "../../../settings/LookAndFeelPreview.svelte";
import { WindowLayoutCards } from "../../../settings/WindowLayoutCards.svelte";
import { LayoutActionShelf } from "./LayoutActionShelf";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import { LayoutEditorText } from "./LayoutEditorText";
import { LayoutLanding } from "./LayoutLanding";
import { LayoutLift } from "./LayoutLift";
import { LayoutPlace } from "./LayoutPlace";
import { LayoutTrayGrid } from "./LayoutTrayGrid";

// #region Types

/** The line beside the components: what it says, its symbol where it has one, and whether it is why something can't be done. */
interface TrayStatus {
    readonly text: string;
    readonly symbol: string | null;
    readonly isProblem: boolean;
}

// #endregion

/** What the editor's tray offers: the presets, the components in their groups and the actions a search narrows. */
export class LayoutTrayModel {
    // #region Static Variables

    /** The narrowest the tray keeps its settings beside its components, as the Mac's. */
    private static readonly settingsRoom = 32 + 320;
    private static readonly leastWidth = 434 + LayoutTrayModel.settingsRoom;

    // #endregion

    // #region Variables

    public readonly presets: WindowLayoutCards;

    /** The components, in the core's groups. */
    public readonly groups = LayoutPieceGroup.all;

    private readonly source: () => LayoutEditorSession;
    private readonly width: () => number;
    private readonly offers: CoreAnswer<OfferLayoutActions>;
    private readonly everyOffer: CoreAnswer<OfferLayoutActions>;
    private shows = $state(false);
    private shelved = $state.raw(LayoutActionShelf.everything);

    /** How the catalog's tiles stand across it. */
    public readonly grid = $derived.by(() => {
        const width = this.width();
        return new LayoutTrayGrid(this.takesTurns ? width : width - LayoutTrayModel.settingsRoom, this.groups);
    });

    private get editor(): LayoutEditorSession {
        return this.source();
    }

    /** Whether the components and the settings take turns, for want of room. */
    public get takesTurns(): boolean {
        return this.width() < LayoutTrayModel.leastWidth;
    }

    /** Whether the settings stand where the two take turns. */
    public get showsSettings(): boolean {
        return this.shows;
    }

    /** The two turns, the settings named for what is picked. */
    public get turns(): readonly Choice<boolean>[] {
        const { selected, selection } = this.editor;
        const picked =
            (selection?.edge ?? selection?.corner)?.title ?? (selected && LayoutEditorText.name(selected.piece));
        return [
            { value: false, label: LayoutEditorText.components },
            { value: true, label: picked ?? LayoutEditorText.thisLayout },
        ];
    }

    /** Whether a piece let go now would leave the layout. */
    public get isAimed(): boolean {
        const { target } = this.editor.carry;
        return target !== null && LayoutLanding.at(target).removes;
    }

    /** What the tray says beside its components. */
    public get status(): TrayStatus {
        const { carry, message } = this.editor;
        const problem = carry.problem ?? (carry.isLifted ? null : message);
        if (problem) return { text: problem, symbol: "info.circle", isProblem: true };
        if (!carry.status) return { text: LayoutEditorText.hint, symbol: null, isProblem: false };
        const symbol = carry.status === LayoutEditorText.aim ? "hand.point.up.left" : "tray.and.arrow.down";
        return { text: carry.status, symbol, isProblem: false };
    }

    /** Which actions the tray lists. */
    public get shelf(): LayoutActionShelf {
        return this.shelved;
    }

    /** The actions a button may run, by section, as the shelf and the search narrow them. */
    public get sections(): readonly LayoutActionSection[] {
        return this.shelved.lists(this.offers.current?.sections ?? []);
    }

    // #endregion

    // #region Constructors

    public constructor(editor: () => LayoutEditorSession, width: () => number) {
        this.source = editor;
        this.width = width;
        const { contents, session } = untrack(editor);
        this.presets = new WindowLayoutCards(session, new LookAndFeelPreview(session, () => contents.space));
        this.offers = new CoreAnswer(session, () => {
            const { search, shown } = this.editor;
            return shown && OfferLayoutActions({ layout: shown, search });
        });
        this.everyOffer = new CoreAnswer(session, () => {
            const { shown } = this.editor;
            return shown && OfferLayoutActions({ layout: shown, search: "" });
        });
        $effect(() => {
            this.shows = this.editor.selection !== null;
        });
    }

    // #endregion

    // #region Actions - Choosing

    public turn(shows: boolean): void {
        this.shows = shows;
    }

    /** Opens the shelves to choose from under `button`: all actions, those in this layout, or one section's. */
    public openShelves(button: HTMLElement): void {
        const { everything, placed } = LayoutActionShelf;
        const sections = LayoutActionShelf.sections(this.everyOffer.current?.sections ?? []);
        this.editor.menus.openShelves(button, [[everything, placed], sections], this.shelved, (shelf) => {
            this.shelved = shelf;
        });
    }

    /** Whether the layout has no room for another `kind`, because it holds the one it may. It may hold many groups of buttons. */
    public isUsedUp(kind: LayoutPieceKind): boolean {
        const { shown } = this.editor;
        if (kind.allowsMany || kind === LayoutPieceKind.actions) return false;
        return shown !== null && LayoutPlace.all(shown).some((place) => place.piece.kind === kind);
    }

    /** Lets go of what is picked, for a click on the tray's empty room, which is the canvas's. */
    public clickRoom(event: MouseEvent): void {
        if (event.target === event.currentTarget) this.editor.letGo();
    }

    // #endregion

    // #region Actions - Adding

    /** Takes a press on the tile of `kind`, which carries a new piece of it. */
    public pressKind(event: PointerEvent & { currentTarget: HTMLElement }, kind: LayoutPieceKind): void {
        if (!this.isUsedUp(kind)) this.editor.carry.press(event, LayoutLift.component(kind));
    }

    /** Adds a piece of `kind` where it first fits, unless the click ends a drag. */
    public clickKind(event: MouseEvent, kind: LayoutPieceKind): void {
        if (!this.isUsedUp(kind) && this.editor.carry.activates(event)) void this.editor.add(kind);
    }

    /** Takes a press on the tile of `command`, which carries a new button of it where the layout has none. */
    public pressAction(
        event: PointerEvent & { currentTarget: HTMLElement },
        command: BrowserCommand,
        placedId: string | null,
    ): void {
        if (!placedId) this.editor.carry.press(event, LayoutLift.action(command));
    }

    /** Adds a button of `command`, or picks the one there is, unless the click ends a drag. */
    public clickAction(event: MouseEvent, command: BrowserCommand, placedId: string | null): void {
        if (!this.editor.carry.activates(event)) return;
        if (placedId) this.editor.pick(placedId);
        else void this.editor.addAction(command);
    }

    // #endregion
}
