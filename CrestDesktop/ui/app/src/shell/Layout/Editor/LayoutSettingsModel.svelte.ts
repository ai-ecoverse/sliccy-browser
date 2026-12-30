import { untrack } from "svelte";

import {
    ChooseCornerRadius,
    ChooseSidebarSpacing,
    CornerRadiusPreset,
    DescribeLayoutPiece,
    GiveLayoutCorner,
    type LayoutCornerOwner,
    type LayoutCornerPlacement,
    LayoutEdge,
    type LayoutPiece,
    SetLayoutBarRows,
    SetLayoutEdgeAutoHides,
    SetLayoutEdgeHidesWithSidebar,
    SidebarSpacing,
} from "@crest/contracts";

import { FrameAnswer } from "../../../core/FrameAnswer.svelte";
import type { Choice } from "../../../settings/controls";
import type { LayoutEditorRegion } from "./LayoutEditorRegion";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";
import { LayoutEditorText } from "./LayoutEditorText";

/** What the editor's settings column shows of what is picked, and the changes it makes. */
export class LayoutSettingsModel {
    // #region Static Variables

    public static readonly spacings: readonly Choice<SidebarSpacing>[] = SidebarSpacing.all.map((value) => ({
        value,
        label: value.title,
    }));

    public static readonly corners: readonly Choice<CornerRadiusPreset | null>[] = CornerRadiusPreset.all.map(
        (value) => ({ value, label: value.title }),
    );

    public static readonly sides: readonly Choice<LayoutEdge>[] = [LayoutEdge.leading, LayoutEdge.trailing].map(
        (value) => ({ value, label: value.title }),
    );

    public static readonly rows: readonly Choice<number>[] = Array.from(
        { length: LayoutEdge.maximumBarRows },
        (_, index) => ({ value: index + 1, label: String(index + 1) }),
    );

    // #endregion

    // #region Variables

    private readonly source: () => LayoutEditorSession;

    /** What the core says of the picked piece. */
    private readonly answer: FrameAnswer<DescribeLayoutPiece>;

    private get editor(): LayoutEditorSession {
        return this.source();
    }

    /** What may be set of the picked piece, and how many pins it holds. */
    public get described(): FrameAnswer<DescribeLayoutPiece>["current"] {
        return this.answer.current;
    }

    /** The side or bar picked, as it stands. */
    public get region(): LayoutEditorRegion | null {
        const edge = this.editor.selection?.edge;
        return this.editor.regions.find((region) => region.edge === edge) ?? null;
    }

    /** The corner picked, as it stands. */
    public get corner(): LayoutCornerPlacement | null {
        const corner = this.editor.selection?.corner;
        return this.editor.standing?.window.corners.find((placed) => placed.corner === corner) ?? null;
    }

    public get spacing(): SidebarSpacing {
        return this.editor.session.appearance.current.sidebarSpacing;
    }

    /** The preset the corner radius reads as, or null while it is one of the person's own. */
    public get radius(): CornerRadiusPreset | null {
        const { cornerRadius } = this.editor.session.appearance.current;
        return (
            CornerRadiusPreset.all.find(
                (preset) => Math.abs(preset.radius - cornerRadius) <= CornerRadiusPreset.tolerance,
            ) ?? null
        );
    }

    // #endregion

    // #region Constructors

    public constructor(editor: () => LayoutEditorSession) {
        this.source = editor;
        this.answer = new FrameAnswer(untrack(editor).session, () => this.question());
        $effect(() => {
            const { button, selected, standing } = this.editor;
            void [button, selected, standing];
            untrack(() => this.answer.ask());
        });
        $effect(() => () => this.answer.end());
    }

    // #endregion

    // #region Actions - Reading

    /** Whether `region` stays shown, for a corner beside it holds its own pieces. */
    public staysShown(region: LayoutEditorRegion): boolean {
        return this.editor.keptShown.includes(region.edge);
    }

    /** What the switch that hides `region` with the sidebar says. */
    public sidebarNote(region: LayoutEditorRegion): string {
        if (!this.editor.sidebar) return LayoutEditorText.noSidebar;
        return this.staysShown(region) ? LayoutEditorText.keptShown : LayoutEditorText.hidesWithSidebarNote;
    }

    /** Who may hold the picked corner. */
    public owners(
        placed: LayoutCornerPlacement,
        all: readonly LayoutCornerOwner[],
    ): readonly Choice<LayoutCornerOwner>[] {
        return all.map((value) => ({ value, label: LayoutEditorText.owner(value, placed.corner) }));
    }

    /** What `piece` is known by: a group by its buttons together, anything else by its kind. */
    public symbol(piece: LayoutPiece): string {
        return (piece.actions?.cells.length ?? 0) > 1 ? "square.grid.2x2" : piece.kind.symbol;
    }

    private question(): DescribeLayoutPiece | null {
        const { button, drawn, facts, selected } = this.editor;
        return selected && drawn && DescribeLayoutPiece({ drawn, facts: facts.edit, id: selected.piece.id, button });
    }

    // #endregion

    // #region Actions - Changing

    public chooseSpacing(spacing: SidebarSpacing): void {
        void this.editor.make([ChooseSidebarSpacing({ spacing })]);
    }

    public chooseCorners(preset: CornerRadiusPreset | null): void {
        if (preset) void this.editor.make([ChooseCornerRadius({ preset })]);
    }

    /** Moves the picked side to `edge`, the layout turning round with it. */
    public chooseSide(region: LayoutEditorRegion, edge: LayoutEdge): void {
        if (region.edge !== edge) void this.editor.mirror();
    }

    /** Gives a bar `rows`, no fewer than hold its pieces. */
    public chooseRows(region: LayoutEditorRegion, rows: number): void {
        if (rows >= region.filledRows) void this.editor.change(SetLayoutBarRows({ edge: region.edge, rows }));
    }

    public setHides(region: LayoutEditorRegion, autoHides: boolean): void {
        void this.editor.change(SetLayoutEdgeAutoHides({ edge: region.edge, autoHides }));
    }

    public setHidesWithSidebar(region: LayoutEditorRegion, hidesWithSidebar: boolean): void {
        void this.editor.change(SetLayoutEdgeHidesWithSidebar({ edge: region.edge, hidesWithSidebar }));
    }

    public give(placed: LayoutCornerPlacement, owner: LayoutCornerOwner): void {
        void this.editor.change(GiveLayoutCorner({ corner: placed.corner, owner }));
    }

    // #endregion
}
