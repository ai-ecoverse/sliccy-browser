import { type DeviceLayout, LayoutEdge, type LayoutItem, LayoutPieceKind, type LayoutRegion } from "@crest/contracts";

import { LayoutItems } from "../shell/Layout/LayoutItems";
import { LayoutMark } from "./LayoutMark";

// #region Types

/** One edge of a pictured window: what it holds, how much of the width a side takes, and whether it hides or is a rail. */
export interface PicturedEdge {
    readonly items: readonly LayoutItem[];
    readonly share: string;
    readonly hides: boolean;
    readonly isRail: boolean;
}

/** One piece in the picture, drawn `count` times where it is a group of buttons. */
export interface PicturedMark {
    readonly id: string;
    readonly look: LayoutMark;
    readonly count: number;
}

// #endregion

/** A layout as a small picture draws it, as the Mac's `BrowserLayoutPresetDiagram`: its open edges, round the page. */
export class WindowLayoutDiagram {
    // #region Static Variables

    /** The window width the picture stands for, which a side's width is a share of. */
    private static readonly windowWidth = 1280;

    /** The least of the picture's width a side takes. */
    private static readonly leastShare = 0.09;

    // #endregion

    // #region Variables

    private readonly layout: DeviceLayout | null;

    public readonly leading: PicturedEdge | null;
    public readonly top: PicturedEdge | null;
    public readonly bottom: PicturedEdge | null;
    public readonly trailing: PicturedEdge | null;

    /** Whether the title bar hides, the window's buttons with it. */
    public get hidesTitleBar(): boolean {
        return this.layout?.regions.some((region) => region.edge === LayoutEdge.top && region.autoHides) ?? false;
    }

    // #endregion

    // #region Constructors

    /** The picture of `layout`, or of a window with nothing round its page before there is one. */
    public constructor(layout: DeviceLayout | null) {
        this.layout = layout;
        this.leading = this.edge(LayoutEdge.leading);
        this.top = this.edge(LayoutEdge.top);
        this.bottom = this.edge(LayoutEdge.bottom);
        this.trailing = this.edge(LayoutEdge.trailing);
    }

    // #endregion

    // #region Actions - Reading

    /** The marks of the pieces in `items`, less those that show only while they have something to. */
    public static marks(items: readonly LayoutItem[]): readonly PicturedMark[] {
        return LayoutItems.pieces(items)
            .filter((piece) => !piece.kind.isConditional && piece.kind !== LayoutPieceKind.pinnedExtensions)
            .map((piece) => ({
                id: piece.id,
                look: LayoutMark.of(piece.kind),
                count: piece.actions?.cells.length ?? LayoutMark.of(piece.kind).count,
            }));
    }

    private edge(edge: LayoutEdge): PicturedEdge | null {
        const region = this.layout?.regions.find((candidate) => candidate.edge === edge && candidate.extent > 0);
        return region ? WindowLayoutDiagram.pictured(region) : null;
    }

    private static pictured(region: LayoutRegion): PicturedEdge {
        const share = Math.max(WindowLayoutDiagram.leastShare, region.extent / WindowLayoutDiagram.windowWidth);
        return {
            items: region.items,
            share: `${share * 100}%`,
            hides: region.autoHides,
            isRail: region.edge.isSide && region.extent <= LayoutEdge.railMaximumWidth,
        };
    }

    // #endregion
}
