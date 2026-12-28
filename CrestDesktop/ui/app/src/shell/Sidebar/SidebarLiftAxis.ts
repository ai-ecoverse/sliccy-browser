import {
    CarryArrangement,
    type CarryPoint,
    type CarryTileRun,
    DesignSpacing,
    type LayoutFrame,
} from "@crest/contracts";

/** The way a list of tabs runs, which decides how a lift measures its rows and makes room among them. */
export class SidebarLiftAxis {
    // #region Static Variables

    /** Rows one under another, as down a sidebar. */
    private static readonly down = new SidebarLiftAxis(CarryArrangement.listDown, CarryArrangement.grid, null);

    /** Chips side by side, as across a bar. */
    private static readonly across = new SidebarLiftAxis(CarryArrangement.chipsAcross, CarryArrangement.stripAcross, {
        isAcross: true,
        tileWidth: 32,
        tileHeight: 30,
        spacing: DesignSpacing.extraExtraSmall.points,
        lines: 1,
        lineSpacing: 0,
    });

    /** What stands its tabs side by side. */
    private static readonly bar = ".sidebar.across";

    // #endregion

    // #region Variables

    /** How the core reads the list's rows. */
    public readonly rows: CarryArrangement;

    /** How the core reads the pinned tabs before them. */
    public readonly pins: CarryArrangement;

    /** The line the pinned tabs' tiles stand in, or null in the sidebar's grid. */
    public readonly pinRun: CarryTileRun | null;

    // #endregion

    // #region Constructors

    private constructor(rows: CarryArrangement, pins: CarryArrangement, pinRun: CarryTileRun | null) {
        this.rows = rows;
        this.pins = pins;
        this.pinRun = pinRun;
    }

    // #endregion

    // #region Actions - Reading

    /** The way the list that holds `element` runs. */
    public static of(element: Element): SidebarLiftAxis {
        return element.closest(SidebarLiftAxis.bar) ? SidebarLiftAxis.across : SidebarLiftAxis.down;
    }

    /** Where `box` starts along the list. */
    public start(box: DOMRect): number {
        return this.rows.runsAcross ? box.left : box.top;
    }

    /** Where `box` ends along the list. */
    public end(box: DOMRect): number {
        return this.rows.runsAcross ? box.right : box.bottom;
    }

    /** How far a computed `translate` moves an element along the list. */
    public distance(translate: string): number {
        const [x, y] = translate.split(" ");
        return Number.parseFloat((this.rows.runsAcross ? x : y) ?? "0") || 0;
    }

    /** Where what `element` holds counts from: its own corner, or the start of what it scrolls. */
    public origin(element: HTMLElement): CarryPoint {
        const { x, y } = element.getBoundingClientRect();
        return this.rows.runsAcross ? { x: x - element.scrollLeft, y } : { x, y: y - element.scrollTop };
    }

    // #endregion

    // #region Actions - Placing

    /** The `translate` that moves an element `room` along the list. */
    public translate(room: number): string {
        return this.rows.runsAcross ? `${room}px 0px` : `0px ${room}px`;
    }

    /** `box` moved `room` back along the list. */
    public back(box: DOMRect, room: number): DOMRect {
        return this.rows.runsAcross
            ? new DOMRect(box.x - room, box.y, box.width, box.height)
            : new DOMRect(box.x, box.y - room, box.width, box.height);
    }

    /** `frame` with the `gap` that follows it in the list. */
    public lengthened(frame: LayoutFrame, gap: number): LayoutFrame {
        return this.rows.runsAcross ? { ...frame, width: frame.width + gap } : { ...frame, height: frame.height + gap };
    }

    /** The room the list `own` takes a pointer in: as long as itself, never under `least`, and as broad as its `page`. */
    public reach(own: LayoutFrame, page: LayoutFrame, least: number): LayoutFrame {
        return this.rows.runsAcross
            ? { x: own.x, y: page.y, width: Math.max(own.width, least), height: page.height }
            : { x: page.x, y: own.y, width: page.width, height: Math.max(own.height, least) };
    }

    // #endregion
}
