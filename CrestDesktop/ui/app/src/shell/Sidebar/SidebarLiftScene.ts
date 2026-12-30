import {
    CarryArrangement,
    CarryFolderZone,
    CarryPageZone,
    type CarryPoint,
    type CarryRow,
    type CarryRowId,
    type CarryScene,
    CarrySectionZone,
    CarrySpaceZone,
    CarryTabsSection,
    type CarryZone,
    DesignLayout,
    DesignSpacing,
    type LayoutFrame,
    SidebarRowKind,
    TabPlacement,
} from "@crest/contracts";

import type { WindowAppearance } from "../../appearance/WindowAppearance.svelte";
import { SidebarLayout } from "../SidebarLayout";
import { SidebarLiftAxis } from "./SidebarLiftAxis";
import { SidebarLiftGeometry } from "./SidebarLiftGeometry";
import { SidebarLiftReach } from "./SidebarLiftReach";

// #region Types

/** One Space's page as it was measured, before the lift made room in it. */
interface MeasuredPage {
    /** Names the page's viewport and its list's scroll region to the core. */
    readonly id: string;
    readonly spaceId: string;
    readonly page: HTMLElement;
    readonly list: HTMLElement | null;
    readonly grid: HTMLElement | null;
    /** Names what shows the pinned tiles: the page, or the piece of the window's layout they stand in apart from it. */
    readonly pinsId: string;
    readonly pinsPlace: HTMLElement;
    /** The way its list runs. */
    readonly axis: SidebarLiftAxis;
    /** The way its pinned tiles run. */
    readonly pinsAxis: SidebarLiftAxis;
    /** The list's rows and zones, counted from the top of what it scrolls. */
    readonly rows: readonly CarryRow[];
    readonly zones: readonly CarryZone[];
    /** The pinned tiles, counted from their grid. */
    readonly tiles: readonly CarryRow[];
}

// #endregion

/**
 * Where a lift finds the sidebar's rows and what it may aim at. The rows are
 * measured once, as they rest with everything the lift carries still among
 * them, and stand wherever their list and grid lie by the time the core asks.
 */
export class SidebarLiftScene {
    // #region Static Variables

    /** While it is on the sidebar, its rows rest and what the lift hides is laid out. */
    private static readonly measuring = "data-lift-measuring";

    /** What every zone the sidebar draws shares, an empty list keeping room for a pointer to find it. */
    private static readonly anyZone = {
        minimumHeight: DesignSpacing.medium.points,
        spaceId: null,
        scrollRegionId: null,
        viewportId: null,
        holder: null,
        arrangement: CarryArrangement.listDown,
        tiles: null,
        arrivingLength: null,
    } as const;

    // #endregion

    // #region Variables

    private readonly area: HTMLElement;
    private readonly reach: SidebarLiftReach;
    private readonly spaceId: string;
    private readonly appearance: WindowAppearance;
    private readonly pages: readonly MeasuredPage[];
    /** The lifted row where the outline shows none, as for a tab of a folder's preview. */
    private readonly source: CarryRow | null;
    private rowGap = 0;
    private readAt: string | null = null;

    // #endregion

    // #region Constructors

    /** Measures every page `reach` finds in `area`, for a lift of `source` from its Space, pressed where it stands. */
    public constructor(area: HTMLElement, reach: SidebarLiftReach, source: CarryRow, appearance: WindowAppearance) {
        this.area = area;
        this.reach = reach;
        this.spaceId = source.spaceId;
        this.appearance = appearance;
        area.toggleAttribute(SidebarLiftScene.measuring, true);
        try {
            this.pages = [...reach.pagesIn(area, source.spaceId)].map(([spaceId, page]) =>
                this.measure(spaceId, page, source.key),
            );
        } finally {
            area.toggleAttribute(SidebarLiftScene.measuring, false);
        }
        const isListed = this.pages.some(({ rows, tiles }) =>
            [...rows, ...tiles].some(({ key }) => key.id === source.key.id),
        );
        this.source = isListed ? null : source;
    }

    // #endregion

    // #region Actions - Measuring

    private measure(spaceId: string, page: HTMLElement, lifted: CarryRowId): MeasuredPage {
        const id = crypto.randomUUID();
        const list = page.querySelector<HTMLElement>(".tab-list");
        const rows: CarryRow[] = [];
        const zones: CarryZone[] = [];
        const tiles: CarryRow[] = [];
        let grid: HTMLElement | null = null;
        const axis = SidebarLiftAxis.of(page);
        const sections = SidebarLiftReach.partsOf(page).flatMap((part) => [
            ...part.querySelectorAll<HTMLElement>("[data-list-section]"),
        ]);
        for (const element of sections) {
            const placement = TabPlacement.named(element.dataset.listSection);
            if (!placement || element.offsetParent === null) continue;
            const section = CarryTabsSection({ placement, folderId: element.dataset.listFolder || null });
            const shared = { spaceId, section, parent: null, shown: true, holder: null };
            if (placement.isGrid) {
                grid = element;
                const pinsAxis = SidebarLiftAxis.of(element);
                const from = pinsAxis.origin(element);
                for (const tile of SidebarLiftGeometry.rowsOf(element))
                    tiles.push({
                        ...shared,
                        key: { kind: SidebarRowKind.tab, id: tile.dataset.row ?? "" },
                        frame: SidebarLiftScene.frame(tile, from),
                        scrollRegionId: null,
                        arrangement: pinsAxis.pins,
                    });
                continue;
            }
            const from = axis.origin(list ?? page);
            const row = { ...shared, scrollRegionId: list ? id : null, arrangement: axis.rows };
            const zone = {
                ...SidebarLiftScene.anyZone,
                spaceId,
                scrollRegionId: row.scrollRegionId,
                viewportId: id,
                arrangement: axis.rows,
            };
            const own = SidebarLiftScene.frame(element, from);
            // A list takes what is level with it anywhere across its page, however far in its rows stand.
            const frame = axis.reach(own, SidebarLiftScene.frame(page, from), SidebarLiftScene.anyZone.minimumHeight);
            zones.push({ ...zone, target: CarrySectionZone({ list: section }), frame });
            const gap = SidebarLiftScene.gapOf(element);
            this.rowGap = gap;
            for (const shown of SidebarLiftGeometry.rowsOf(element)) {
                const rowId = shown.dataset.row ?? "";
                const folder = shown.closest<HTMLElement>(".folder-section");
                if (shown.dataset.folder && folder) {
                    // What a folder shows inside goes wherever its row does.
                    const key = { kind: SidebarRowKind.folder, id: rowId };
                    rows.push({ ...row, key, frame: axis.lengthened(SidebarLiftScene.frame(folder, from), gap) });
                    if (shown.matches('[data-collapsed="true"]')) {
                        const target = CarryFolderZone({ folderId: rowId });
                        zones.push({ ...zone, target, frame: SidebarLiftScene.frame(shown, from) });
                    }
                    continue;
                }
                const isSplit = shown.matches(".split-card");
                const key = { kind: isSplit ? SidebarRowKind.split : SidebarRowKind.tab, id: rowId };
                rows.push({ ...row, key, frame: axis.lengthened(SidebarLiftScene.frame(shown, from), gap) });
                if (!isSplit) continue;
                const members = (shown.dataset.members ?? "").split(" ").filter(Boolean);
                const isCollapsed = shown.querySelector('.split-header[aria-expanded="false"]') !== null;
                if (isCollapsed && !members.includes(lifted.id)) {
                    // A collapsed split is one row, whichever of its tabs it shows, so they share its width.
                    const card = SidebarLiftScene.frame(shown, from);
                    const width = card.width / members.length;
                    for (const [index, memberId] of members.entries())
                        rows.push({
                            ...row,
                            key: { kind: SidebarRowKind.tab, id: memberId },
                            frame: { ...card, x: card.x + index * width, width },
                            parent: key,
                        });
                    continue;
                }
                const between = SidebarLiftScene.gapOf(shown);
                for (const member of shown.querySelectorAll<HTMLElement>("[data-motion-tab]")) {
                    const memberId = member.dataset.motionTab ?? "";
                    if (isCollapsed && memberId !== lifted.id) continue;
                    rows.push({
                        ...row,
                        key: { kind: SidebarRowKind.tab, id: memberId },
                        frame: axis.lengthened(SidebarLiftScene.frame(member, from), between),
                        parent: key,
                    });
                }
            }
        }
        const pinsPlace = grid?.closest<HTMLElement>(".pins-place") ?? page;
        return {
            id,
            spaceId,
            page,
            list,
            grid,
            pinsId: pinsPlace === page ? id : crypto.randomUUID(),
            pinsPlace,
            axis,
            pinsAxis: SidebarLiftAxis.of(grid ?? page),
            rows,
            zones,
            tiles,
        };
    }

    /** Where `element` stands from `from`. */
    private static frame(element: HTMLElement, from: CarryPoint): LayoutFrame {
        const { x, y, width, height } = element.getBoundingClientRect();
        return { x: x - from.x, y: y - from.y, width, height };
    }

    /** The room between the rows `element` holds. */
    private static gapOf(element: HTMLElement): number {
        return Number.parseFloat(getComputedStyle(element).rowGap) || 0;
    }

    // #endregion

    // #region Actions - Reading

    /** The page of the Space `spaceId`, if the lift reaches one. */
    public pageOf(spaceId: string | null): HTMLElement | undefined {
        return this.pages.find((page) => page.spaceId === spaceId)?.page;
    }

    /** The list under `point`, which scrolls as a lift nears its ends. */
    public listAt({ x, y }: CarryPoint): HTMLElement | null {
        for (const { list } of this.pages) {
            const bounds = list?.getBoundingClientRect();
            if (bounds && x >= bounds.left && x <= bounds.right && y >= bounds.top && y <= bounds.bottom) return list;
        }
        return null;
    }

    /** The scene as it stands in the window now, and whether its lists have moved since it was last read. */
    public read(): { readonly scene: CarryScene; readonly contentMoved: boolean } {
        const { area, pages, appearance, rowGap } = this;
        const rows: CarryRow[] = this.source ? [this.source] : [];
        const zones = this.windowZones();
        const lists = pages.map(({ axis, list, page }) => axis.origin(list ?? page));
        for (const [index, page] of pages.entries()) {
            rows.push(...SidebarLiftScene.standing(page.rows, lists[index]));
            zones.push(...SidebarLiftScene.standing(page.zones, lists[index]));
            if (!page.grid) continue;
            rows.push(...SidebarLiftScene.standing(page.tiles, page.pinsAxis.origin(page.grid)));
            zones.push(this.tilesZone(page, page.grid));
        }
        const readAt = lists.map(({ x, y }) => `${x} ${y}`).join();
        const contentMoved = readAt !== this.readAt;
        this.readAt = readAt;
        const scene: CarryScene = {
            rows,
            marks: [],
            zones,
            columns: pages.map(({ id, spaceId, page }) => ({
                spaceId,
                frame: SidebarLiftGeometry.frameOf(page),
                viewportId: id,
            })),
            viewports: pages.flatMap(({ id, page, pinsId, pinsPlace }) => [
                { id, frame: SidebarLiftGeometry.frameOf(page) },
                ...(pinsId === id ? [] : [{ id: pinsId, frame: SidebarLiftGeometry.frameOf(pinsPlace) }]),
            ]),
            scrollRegions: pages.flatMap(({ id, list }) =>
                list ? [{ id, frame: SidebarLiftGeometry.frameOf(list) }] : [],
            ),
            cards: this.cards().map((card) => ({ spaceId: this.spaceId, frame: SidebarLiftGeometry.frameOf(card) })),
            holders: [],
            bounds: { x: 0, y: 0, width: innerWidth, height: innerHeight },
            metrics: {
                rowHeight: DesignLayout.sidebarRowHeight.points * appearance.current.tabSize + rowGap,
                folderIndent: DesignSpacing.large.points,
                previewRowHeight: DesignLayout.sidebarRowHeight.points,
                partsReach: DesignLayout.sidebarDropPartsReach,
                partLength: DesignLayout.sidebarDropPartLength,
                floatingPartSize: DesignLayout.sidebarFloatingDropPartSize,
                floatingGap: DesignSpacing.small.points,
            },
            readsRightToLeft: area.matches(":dir(rtl)"),
        };
        return { scene, contentMoved };
    }

    /** The Space tiles, and the page row whose cards a lift may join, clear of a sidebar that floats over it. */
    private windowZones(): CarryZone[] {
        const zones: CarryZone[] = [...this.area.querySelectorAll<HTMLElement>("[data-space]")].map((tile) => ({
            ...SidebarLiftScene.anyZone,
            target: CarrySpaceZone({ spaceId: tile.dataset.space ?? "" }),
            frame: SidebarLiftGeometry.frameOf(tile),
        }));
        const row = this.reach.cardsBeside(this.area);
        if (!row) return zones;
        const { left, right, top, height } = row.getBoundingClientRect();
        const sidebar = this.area.getBoundingClientRect();
        const isAfter = this.appearance.current.sidebarOnRight;
        const start = isAfter ? left : Math.max(left, sidebar.right);
        const end = isAfter ? Math.min(right, sidebar.left) : right;
        zones.push({
            ...SidebarLiftScene.anyZone,
            target: CarryPageZone({ spaceId: this.spaceId }),
            frame: { x: start, y: top, width: Math.max(0, end - start), height },
            spaceId: this.spaceId,
        });
        return zones;
    }

    private cards(): Element[] {
        return [
            ...(this.reach.cardsBeside(this.area)?.querySelectorAll(":scope > .page-column:not(.page-placeholder)") ??
                []),
        ];
    }

    /** The pinned grid, which the core lays the tiles out in as the grid itself does. */
    private tilesZone({ pinsId, spaceId, pinsAxis }: MeasuredPage, grid: HTMLElement): CarryZone {
        const { tabSize, pinSpacing, pinLayout, pinsFillRow } = this.appearance.current;
        const placement = TabPlacement.pinned;
        return {
            ...SidebarLiftScene.anyZone,
            target: CarrySectionZone({ list: CarryTabsSection({ placement, folderId: null }) }),
            frame: SidebarLiftGeometry.frameOf(grid),
            spaceId,
            viewportId: pinsId,
            arrangement: pinsAxis.pins,
            tiles: {
                preferredColumns: pinLayout.preferredColumns,
                fillsLastLine: pinsFillRow,
                scale: tabSize,
                tileHeight: Math.max(DesignLayout.sidebarMinimumPinHeight, DesignLayout.sidebarPinHeight * tabSize),
                tileSpacing: pinSpacing,
                minimumTileWidth: SidebarLayout.minimumPinWidth(tabSize),
                run: pinsAxis.pinRun,
                holds: null,
                showsPlaces: false,
                opensPlace: false,
            },
        };
    }

    /** `parts` as they stand in the window, measured from `origin`. */
    private static standing<Part extends CarryRow | CarryZone>(parts: readonly Part[], origin: CarryPoint): Part[] {
        return parts.map((part) => ({
            ...part,
            frame: { ...part.frame, x: part.frame.x + origin.x, y: part.frame.y + origin.y },
        }));
    }

    // #endregion
}
