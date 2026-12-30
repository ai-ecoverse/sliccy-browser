import {
    type LayoutColumnFacts,
    LayoutEdge,
    LayoutPiece,
    LayoutPieceGroup,
    LayoutPieceKind,
    PlaceSideBlocks,
} from "@crest/contracts";

import { CoreAnswer } from "../../../core/CoreAnswer.svelte";
import type { CoreConnection } from "../../../Session";
import { LayoutFaceRoom } from "./LayoutFaceRoom";
import { LayoutLift } from "./LayoutLift";

/**
 * How the editor pictures a component as a piece of it starts down a sidebar,
 * as the Mac's `BrowserLayoutComponentSamples`: the tray's tile shows it, and
 * a new piece carried under the pointer does.
 */
export class LayoutComponentSamples {
    // #region Static Variables

    /** How many columns the standard sidebar stands on. */
    private static readonly sideColumns = 6;

    // #endregion

    // #region Variables

    private readonly answers: ReadonlyMap<LayoutPieceKind, CoreAnswer<PlaceSideBlocks>>;

    /** How wide a piece stands down the standard sidebar. */
    public get width(): number {
        return LayoutEdge.standardSideWidth - 2 * LayoutPieceKind.sideInsetPoints;
    }

    // #endregion

    // #region Constructors

    /** The components' pictures, which stand by what `facts` answers for a side whose pins have so many rows. */
    public constructor(session: CoreConnection, facts: (pinRows: number) => LayoutColumnFacts | null) {
        const pinRows = LayoutComponentSamples.rows(LayoutPieceKind.pinnedTabs);
        const kinds = LayoutPieceGroup.all.flatMap((group) => group.members);
        this.answers = new Map(
            kinds.map((kind) => [
                kind,
                new CoreAnswer(session, () => {
                    const column = facts(pinRows);
                    return (
                        column &&
                        PlaceSideBlocks({
                            items: [LayoutComponentSamples.piece(kind)],
                            width: LayoutEdge.standardSideWidth,
                            inRail: false,
                            facts: column,
                        })
                    );
                }),
            ]),
        );
    }

    // #endregion

    // #region Actions - Reading

    /** Whether `kind` stands down a sidebar, as every component but a group of buttons does. */
    public static standsDown(kind: LayoutPieceKind): boolean {
        return kind.side !== null && kind.controlUnits === null;
    }

    /** A piece of `kind` as it starts down a sidebar. */
    public static piece(kind: LayoutPieceKind): LayoutPiece {
        const { piece } = LayoutLift.component(kind);
        return LayoutPiece({ ...piece, units: LayoutComponentSamples.rows(kind) });
    }

    /** How tall a piece of `kind` starts, or null before the core has said. */
    public height(kind: LayoutPieceKind): number | null {
        return this.answers.get(kind)?.current?.blocks[0]?.height ?? null;
    }

    /** The room such a piece has for what it shows. */
    public room(kind: LayoutPieceKind): LayoutFaceRoom {
        return LayoutFaceRoom.starting(
            this.width,
            LayoutComponentSamples.sideColumns,
            LayoutComponentSamples.rows(kind),
        );
    }

    private static rows(kind: LayoutPieceKind): number {
        return Math.max(1, kind.side?.standard ?? 1);
    }

    // #endregion
}
