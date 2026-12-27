import { untrack } from "svelte";

import {
    type BrowserCommand,
    type LayoutActionSection,
    LayoutPieceGroup,
    type LayoutPieceKind,
    OfferLayoutActions,
} from "@crest/contracts";

import { CoreAnswer } from "../../../core/CoreAnswer.svelte";
import type { Choice } from "../../../settings/controls";
import { LookAndFeelPreview } from "../../../settings/LookAndFeelPreview.svelte";
import { WindowLayoutCards } from "../../../settings/WindowLayoutCards.svelte";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import { LayoutEditorText } from "./LayoutEditorText";
import { LayoutLanding } from "./LayoutLanding";
import { LayoutLift } from "./LayoutLift";
import { LayoutPlace } from "./LayoutPlace";

/** What the editor's tray offers: the presets, the components in their groups and the actions a search narrows. */
export class LayoutTrayModel {
    // #region Static Variables

    /** The narrowest the tray keeps its settings beside its components, as the Mac's. */
    private static readonly leastWidth = 434 + 32 + 320;

    // #endregion

    // #region Variables

    public readonly presets: WindowLayoutCards;

    /** The components, in the core's groups. */
    public readonly groups = LayoutPieceGroup.all;

    private readonly source: () => LayoutEditorSession;
    private readonly width: () => number;
    private readonly offers: CoreAnswer<OfferLayoutActions>;
    private shows = $state(false);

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
        const picked = (selection?.edge ?? selection?.corner)?.title ?? selected?.piece.kind.title;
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
    public get status(): string {
        return this.editor.carry.status ?? this.editor.message ?? LayoutEditorText.hint;
    }

    /** The actions a button may run, by section, as the search narrows them. */
    public get sections(): readonly LayoutActionSection[] {
        return this.offers.current?.sections ?? [];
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
        $effect(() => {
            this.shows = this.editor.selection !== null;
        });
    }

    // #endregion

    // #region Actions - Choosing

    public turn(shows: boolean): void {
        this.shows = shows;
    }

    /** Whether the layout has no room for another `kind`, because it holds the one it may. */
    public isUsedUp(kind: LayoutPieceKind): boolean {
        const { shown } = this.editor;
        return !kind.allowsMany && shown !== null && LayoutPlace.all(shown).some((place) => place.piece.kind === kind);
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
