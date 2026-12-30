import { untrack } from "svelte";

import {
    DescribeLayout,
    type DeviceLayout,
    type LayoutCornerPlacement,
    type LayoutDescription,
    type LayoutDrawingFacts,
    LayoutEdge,
    type LayoutEdgePlacement,
    LayoutPieceKind,
    PlaceWindow,
    type WindowButtonsPlacement,
    type WindowFacts,
    type WindowPlacement,
} from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import { FrameAnswer } from "../../core/FrameAnswer.svelte";
import type { CoreConnection } from "../../Session";

// #region Types

/** What the window's layout is placed by: its size, how its sidebar shows and how its pieces draw. */
export interface WindowLayoutSource {
    readonly layout: DeviceLayout | null;
    readonly width: number;
    readonly height: number;
    readonly sidebarWidth: number;
    readonly sidebarShown: boolean;
    readonly sidebarDocked: boolean;
    readonly pageOnly: boolean;
    readonly isFullScreen: boolean;
    readonly widgetsHeight: number;
    readonly tabRowPitch: number;
    readonly spaceCount: number;
}

/** Everything the placement depends on but the two lengths it holds between. */
interface PlacedBy {
    readonly layout: DeviceLayout;
    readonly facts: WindowFacts;
}

// #endregion

/**
 * The window's chrome as the core places this device's layout in it, as the
 * Mac's `BrowserRootModel.windowPlan`: which edges stand and what each holds,
 * where the window's own buttons are, and what hides. The layout the person
 * customized and the one their settings describe are drawn alike from it.
 *
 * The core says between which widths of the window and its sidebar nothing
 * changes place (`LayoutHold`), so a resize asks again only as it leaves them;
 * the lengths between are the style sheet's.
 */
export class WindowLayout {
    // #region Static Variables

    /** The room a page leaves beside a docked side, as the Mac's designed column gap. */
    private static readonly columnGap = 8;

    /** A button held in the address field, as the site-control trigger draws. */
    private static readonly heldSize = 28;

    // #endregion

    // #region Variables

    private readonly source: WindowLayoutSource;
    private readonly description: CoreAnswer<DescribeLayout>;
    private readonly answer: FrameAnswer<PlaceWindow>;
    private asked: PlacedBy | null = null;

    /** What the core says of the layout wherever it stands, or null before it has. */
    public get described(): LayoutDescription | null {
        return this.description.current;
    }

    /** The layout as a window draws it, or null before the core has given the device's. */
    private readonly drawn: DeviceLayout | null = $derived.by(
        () => this.description.current?.inWindow ?? this.source.layout,
    );

    /** What the core places the layout by, or null before the window has a size. */
    public get facts(): WindowFacts | null {
        return this.placedBy()?.facts ?? null;
    }

    /** Where the core stands the layout in the window, or null before it first answers. */
    public get placement(): WindowPlacement | null {
        return this.answer.current;
    }

    /** The window's own buttons, or null where the layout's pieces hold them or none show. */
    public get buttons(): WindowButtonsPlacement | null {
        return this.placement?.buttons ?? null;
    }

    /** The bar along the window's top, or null where the layout has none. */
    public readonly top: LayoutEdgePlacement | null = $derived.by(() => this.at(LayoutEdge.top));

    /** The bar along the window's bottom, or null where the layout has none. */
    public readonly bottom: LayoutEdgePlacement | null = $derived.by(() => this.at(LayoutEdge.bottom));

    /** The side the sidebar's card holds, or null where the layout has none. */
    public readonly side: LayoutEdgePlacement | null = $derived.by(() => {
        const edge = this.described?.sidebar;
        return edge ? this.at(edge) : null;
    });

    /** Whether the layout hides the sidebar until the pointer reaches its edge, or null before the core says which side it is. */
    public readonly hidesSidebar: boolean | null = $derived.by(() => {
        const { described, drawn } = this;
        return described && (drawn?.regions.find(({ edge }) => edge === described.sidebar)?.autoHides ?? false);
    });

    /** The side across the window from the sidebar, or null where the layout has one side or none. */
    public readonly farSide: LayoutEdgePlacement | null = $derived.by(
        () => this.placement?.edges.find(({ edge }) => edge.isSide && edge !== this.described?.sidebar) ?? null,
    );

    /** How much of the window's width the side across from the sidebar takes from the page. */
    public readonly farSideWidth: number = $derived.by(() => this.farSide?.reserve ?? 0);

    /** The corners that are sections of their own, which hold a row each. */
    public readonly ownCorners: readonly LayoutCornerPlacement[] = $derived.by(
        () => this.placement?.corners.filter(({ owner, row }) => owner.holdsPieces && row !== null) ?? [],
    );

    /** How far the page stands below the window's top: the top bar, or the band the window's buttons keep clear. */
    public readonly titleBarHeight: number = $derived.by(() => this.top?.reserve ?? this.buttons?.band?.reserve ?? 0);

    /** How deep the strip along the window's top is, wherever it stands: over the page while it hides. */
    public readonly titleBarDepth: number = $derived.by(
        () => this.top?.frame.height ?? this.buttons?.band?.frame.height ?? 0,
    );

    /** Whether the strip along the window's top hides, its buttons with it. */
    public readonly titleBarHides: boolean = $derived.by(() => this.top?.hides ?? this.buttons?.hides ?? false);

    /** How much wider the docked sidebar stands than as the core last placed it, while a drag only moves lengths. */
    private readonly drift: number = $derived.by(() => {
        const { side } = this;
        return side && side.reserve > 0 ? this.sideWidth(this.source.sidebarWidth) - side.frame.width : 0;
    });

    /** How far in from the window's left the strip along its top starts, past a sidebar that reaches the top. */
    public readonly titleBarStart: number = $derived.by(() =>
        this.beside(LayoutEdge.leading, this.top?.frame.x ?? this.buttons?.band?.frame.x ?? 0),
    );

    /** How far short of the window's right the strip along its top stops, before a side or a corner that reaches the top. */
    public readonly titleBarEnd: number = $derived.by(() => {
        if (this.titleBarHides) return 0;
        const side = this.at(LayoutEdge.trailing);
        const inset = this.top?.endInset ?? (side?.startInset === 0 ? side.reserve : 0);
        return this.beside(LayoutEdge.trailing, inset);
    });

    /** How far the pieces of a top bar stop short of its strip's end, for the window's buttons while both hide. */
    public readonly titleBarClearance: number = $derived.by(() => (this.titleBarHides ? (this.top?.endInset ?? 0) : 0));

    /** How far the page stands above the window's bottom. */
    public readonly bottomBarHeight: number = $derived.by(() => this.bottom?.reserve ?? 0);

    /** How far the docked sidebar stands below the window's top, under what takes the corner. */
    public readonly sideTop: number = $derived.by(() => this.side?.startInset ?? 0);

    /** How far the docked sidebar stands above the window's bottom, over what takes the corner. */
    public readonly sideBottom: number = $derived.by(() => this.side?.endInset ?? 0);

    // #endregion

    // #region Constructors

    /** Places the device's layout as `source` says the window stands. */
    public constructor(session: CoreConnection, source: WindowLayoutSource) {
        this.source = source;
        this.description = new CoreAnswer(session, () =>
            source.layout ? DescribeLayout({ layout: source.layout }) : null,
        );
        this.answer = new FrameAnswer(session, () => this.question());
        $effect(() => {
            const next = this.placedBy();
            untrack(() => this.follow(next));
        });
        $effect(() => () => this.answer.end());
    }

    // #endregion

    // #region Actions - Placing

    /** How the core places `edge`, or null where the layout keeps nothing there. */
    public at(edge: LayoutEdge): LayoutEdgePlacement | null {
        return this.placement?.edges.find((placed) => placed.edge === edge) ?? null;
    }

    /** How far a bar that stops `inset` short of the end where `edge` is does now, beside a sidebar a drag moves. */
    public beside(edge: LayoutEdge, inset: number): number {
        return inset > 0 && this.side?.edge === edge ? inset + this.drift : inset;
    }

    /** How wide the sidebar stands while the person's own width is `chosen`: a rail keeps its own. */
    public sideWidth(chosen: number): number {
        const { side } = this;
        if (!side) return 0;
        return side.form.isRail ? side.depth : chosen;
    }

    /** Asks for the placement `next` needs, unless the one shown holds at its widths. */
    private follow(next: PlacedBy | null): void {
        if (next && this.holds(next)) return;
        this.asked = next;
        this.answer.ask();
    }

    private question(): PlaceWindow | null {
        const { asked } = this;
        return asked && PlaceWindow(asked);
    }

    /** Whether only the window's and its sidebar's widths moved since the shown placement, and not past its hold. */
    private holds(next: PlacedBy): boolean {
        const { asked, placement } = this;
        if (!asked || !placement || asked.layout !== next.layout) return false;
        const { hold } = placement;
        const { facts } = next;
        const kept = asked.facts;
        return (
            facts.width >= hold.leastWidth &&
            facts.width <= hold.mostWidth &&
            facts.sidebarWidth >= hold.leastSidebar &&
            facts.sidebarWidth <= hold.mostSidebar &&
            facts.height === kept.height &&
            facts.sidebarShown === kept.sidebarShown &&
            facts.sidebarDocked === kept.sidebarDocked &&
            facts.pageOnly === kept.pageOnly &&
            facts.isFullScreen === kept.isFullScreen &&
            facts.drawing.widgetsHeight === kept.drawing.widgetsHeight &&
            facts.drawing.tabRowPitch === kept.drawing.tabRowPitch &&
            facts.drawing.spaceCount === kept.drawing.spaceCount
        );
    }

    private placedBy(): PlacedBy | null {
        const { source, drawn } = this;
        const { width, height } = source;
        if (!drawn || width <= 0 || height <= 0) return null;
        return {
            layout: drawn,
            facts: {
                width,
                height,
                sidebarWidth: source.sidebarWidth,
                sidebarShown: source.sidebarShown,
                sidebarDocked: source.sidebarDocked,
                pageOnly: source.pageOnly,
                columnGap: WindowLayout.columnGap,
                drawing: this.drawing(),
                isFullScreen: source.isFullScreen,
            },
        };
    }

    private drawing(): LayoutDrawingFacts {
        const { source } = this;
        const { fieldPoints, sideInsetPoints, unitPoints } = LayoutPieceKind;
        const rows = LayoutEdge.maximumBarRows;
        const rowGap = sideInsetPoints - (fieldPoints - unitPoints);
        return {
            heldWidth: WindowLayout.heldSize,
            heldHeight: WindowLayout.heldSize,
            spanningHeight: rows * fieldPoints + (rows - 1) * rowGap,
            widgetsHeight: source.widgetsHeight,
            tabRowPitch: source.tabRowPitch,
            spaceCount: source.spaceCount,
        };
    }

    // #endregion
}
