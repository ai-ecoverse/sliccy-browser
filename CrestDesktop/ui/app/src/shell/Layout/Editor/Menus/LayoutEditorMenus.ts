import {
    type BrowserCommand,
    HideLayoutAction,
    type LayoutActionSection,
    type LayoutHeldButton,
    type LayoutPiece,
    LayoutPieceSetting,
    RemoveLayoutPiece,
    ReorderLayoutAction,
    ResetLayoutPieceSize,
    SetLayoutHeldButton,
    SizeLayoutPiece,
    type StandingPiece,
    TakeOutLayoutAction,
} from "@crest/contracts";

import type { MenuLayer } from "../../../ContextMenu/MenuLayer.svelte";
import type { MenuLine } from "../../../ContextMenu/MenuLine";
import type { LayoutActionShelf } from "../LayoutActionShelf";
import type { LayoutEditorSession } from "../LayoutEditorSession.svelte";
import { LayoutEditorText } from "../LayoutEditorText";
import { LayoutMenuLine } from "./LayoutMenuLine";

/** The menus the layout editor opens, on the window's one menu layer: a piece's own, a button's, the actions to add and the tray's shelves. */
export class LayoutEditorMenus {
    // #region Static Variables

    /** How far under its button a menu opens. */
    private static readonly gap = 4;

    // #endregion

    // #region Variables

    private readonly editor: LayoutEditorSession;
    private readonly layer: MenuLayer;

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession, layer: MenuLayer) {
        this.editor = editor;
        this.layer = layer;
    }

    // #endregion

    // #region Actions - A Piece

    /**
     * Opens the menu of `piece`, or of its button `cellId`, where `event`
     * happened, as the Mac's `BrowserLayoutEditorPieceMenu`: a group's button
     * is taken out of the group or removed, before what the piece offers.
     */
    public openPiece(event: MouseEvent, piece: LayoutPiece, stood: StandingPiece, cellId: string | null): void {
        event.preventDefault();
        event.stopPropagation();
        if (!this.editor.takesChanges || this.editor.isHolding) return;
        const groups = [this.ofButton(piece, cellId), this.ofSize(piece, stood), this.ofRemoval(piece)].filter(
            (group) => group.length > 0,
        );
        const lines = groups.flatMap((group, index) => (index > 0 ? [LayoutMenuLine.separator(), ...group] : group));
        void this.layer.present({ clientX: event.clientX, clientY: event.clientY, label: piece.kind.title }, lines);
    }

    private ofButton(piece: LayoutPiece, cellId: string | null): readonly MenuLine[] {
        if (!cellId || !piece.actions) return [];
        return [
            ...this.ofTakingOut(piece, cellId),
            new LayoutMenuLine({
                title: "Remove from Layout",
                symbol: "minus.circle",
                perform: () => void this.editor.change(RemoveLayoutPiece({ id: cellId })),
            }),
        ];
    }

    private ofSize(piece: LayoutPiece, stood: StandingPiece): readonly MenuLine[] {
        const { span } = stood.resizing;
        if (!span || !(span.grows || span.maximum > span.minimum)) return [];
        const { breadth, grows, id, lead } = piece;
        const grow = new LayoutMenuLine({
            title: "Grow",
            symbol: stood.form.isAcross ? "arrow.left.and.right" : "arrow.up.and.down",
            isOn: grows,
            perform: () => void this.editor.change(SizeLayoutPiece({ id, units: null, grows: !grows, breadth, lead })),
        });
        const standard = new LayoutMenuLine({
            title: "Default Size",
            symbol: "arrow.counterclockwise",
            perform: () => void this.editor.change(ResetLayoutPieceSize({ id })),
        });
        return span.grows ? [grow, standard] : [standard];
    }

    private ofRemoval(piece: LayoutPiece): readonly MenuLine[] {
        if (piece.kind.isRequired) return [];
        const isGroup = (piece.actions?.cells.length ?? 0) > 1;
        return [
            new LayoutMenuLine({
                title: isGroup ? "Remove Group" : "Remove",
                symbol: "minus.circle",
                perform: () => void this.editor.change(RemoveLayoutPiece({ id: piece.id })),
            }),
        ];
    }

    private ofTakingOut(piece: LayoutPiece, cellId: string): readonly MenuLine[] {
        const place = this.editor.placeOf(piece.id);
        const target = place?.target(place.index + 1);
        if (!target) return [];
        return [
            new LayoutMenuLine({
                title: "Take Out of Group",
                symbol: "arrow.up.forward.square",
                perform: () =>
                    void this.editor.change(TakeOutLayoutAction({ cellId, id: crypto.randomUUID(), target })),
            }),
        ];
    }

    // #endregion

    // #region Actions - The Settings Column

    /** Opens the menu of the button `cellId` picked in `piece`, under `button`. */
    public openButton(button: HTMLElement, piece: LayoutPiece, cellId: string): void {
        const cells = piece.actions?.cells ?? [];
        const index = cells.findIndex((cell) => cell.id === cellId);
        this.openUnder(button, [
            new LayoutMenuLine({
                title: "Move Earlier",
                symbol: "arrow.backward",
                isEnabled: index > 0,
                perform: () => void this.editor.change(ReorderLayoutAction({ cellId, index: index - 1 })),
            }),
            new LayoutMenuLine({
                title: "Move Later",
                symbol: "arrow.forward",
                isEnabled: index < cells.length - 1,
                perform: () => void this.editor.change(ReorderLayoutAction({ cellId, index: index + 1 })),
            }),
            ...this.ofButton(piece, cellId),
        ]);
    }

    /** Opens the menu of `held`, a button an address field holds, under `button`. */
    public openHeld(button: HTMLElement, held: LayoutHeldButton): void {
        const { command, hides, id, leads, showsOnHover } = held;
        const hiding = new LayoutMenuLine({
            title: LayoutPieceSetting.hidesButton.title,
            symbol: "eye.slash",
            isOn: hides,
            perform: () => void this.editor.change(HideLayoutAction({ id, hides: !hides })),
        });
        this.openUnder(button, [
            new LayoutMenuLine({
                title: leads ? "Move to End" : "Move to Start",
                symbol: leads ? "arrow.forward.to.line" : "arrow.backward.to.line",
                perform: () => void this.editor.change(SetLayoutHeldButton({ id, leads: !leads, showsOnHover })),
            }),
            ...(command.button?.view.mayHide ? [hiding] : []),
            LayoutMenuLine.separator(),
            new LayoutMenuLine({
                title: "Remove from Field",
                symbol: "minus.circle",
                perform: () => void this.editor.change(RemoveLayoutPiece({ id })),
            }),
        ]);
    }

    /** Opens the actions of `sections` under `button`, each section beside its own row, and hands on the one chosen. */
    public openActions(
        button: HTMLElement,
        sections: readonly LayoutActionSection[],
        choose: (command: BrowserCommand) => void,
    ): void {
        this.openUnder(
            button,
            sections.map(({ actions, section }) =>
                LayoutMenuLine.submenu(
                    section.title,
                    section.symbol,
                    actions.map(
                        ({ command }) =>
                            new LayoutMenuLine({
                                title: LayoutEditorText.action(command),
                                symbol: this.editor.contents.symbol(command),
                                perform: () => choose(command),
                            }),
                    ),
                ),
            ),
        );
    }

    /** Opens the tray's shelves under `button`, the one `shown` checked. */
    public openShelves(
        button: HTMLElement,
        groups: readonly (readonly LayoutActionShelf[])[],
        shown: LayoutActionShelf,
        choose: (shelf: LayoutActionShelf) => void,
    ): void {
        this.openUnder(
            button,
            groups.flatMap((group, index) => [
                ...(index > 0 ? [LayoutMenuLine.separator()] : []),
                ...group.map(
                    (shelf) =>
                        new LayoutMenuLine({
                            title: shelf.title,
                            symbol: shelf.symbol,
                            isOn: shelf.matches(shown),
                            perform: () => choose(shelf),
                        }),
                ),
            ]),
        );
    }

    /** Opens `lines` under `button`. */
    public openUnder(button: HTMLElement, lines: readonly MenuLine[]): void {
        const { bottom, left } = button.getBoundingClientRect();
        void this.layer.present({ clientX: left, clientY: bottom + LayoutEditorMenus.gap }, lines);
    }

    // #endregion
}
