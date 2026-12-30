import { flushSync, tick, untrack } from "svelte";

import {
    AimCarry,
    CarriedFolder,
    CarriedTab,
    type CarryRow,
    type CarryState,
    CarryTabsSection,
    messageOfRejection,
    PlaceSidebarLift,
    type PreparedSidebarLift,
    PrepareSidebarLift,
    type Rejection,
    type SelectedTabs,
    type SidebarLandingPlace,
    SidebarListGap,
    type SidebarOutline,
    type SidebarRowKind,
    type SpaceState,
    TabPlacement,
    ToastNotice,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import { Timed } from "../../animation/Timed";
import { FrameAnswer } from "../../core/FrameAnswer.svelte";
import { LiftDistance } from "../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../core/PointerDrag.svelte";
import { PointerRest } from "../../core/PointerRest";
import { Portal } from "../../Portal";
import type { Session } from "../../Session";
import { SpaceAccess } from "../../spaces/SpaceAccess";
import { WindowNotices } from "../../WindowNotices";
import { PointerHold } from "../PointerHold";
import { SidebarLanding } from "./SidebarLanding";
import { SidebarLiftAxis } from "./SidebarLiftAxis";
import { SidebarLiftCopies } from "./SidebarLiftCopies";
import { SidebarLiftGeometry } from "./SidebarLiftGeometry";
import { SidebarLiftReach } from "./SidebarLiftReach";
import { SidebarLiftScene } from "./SidebarLiftScene";
import type { WindowSidebar } from "./WindowSidebar.svelte";
import { WindowTabDrop } from "./WindowTabDrop";

// #region Types

/** The pressed row and, for a selected row, the ordered roots it carries. */
export interface LiftItem {
    readonly kind: SidebarRowKind;
    readonly id: string;
    readonly carried?: { readonly tabIds: readonly string[]; readonly folderIds: readonly string[] };
}

/** What a lifted selection did where it landed. */
export interface Landing {
    readonly leftSpace: boolean;
    readonly selected: SelectedTabs;
    readonly copies: ReadonlyMap<string, string>;
}

/** How the sidebar's input updates its selection when a lift prepares or lands. */
export interface LiftSelection {
    /** Releases the pinned picks the core left behind. */
    releasePins(tabIds: readonly string[], remaining: SelectedTabs): void;
    /** Carries the selection to its new rows if its revision still matches. */
    landed(landing: Landing): void;
}

/** The lifted row under the pointer, and what the core last said of where it would land. */
export interface Lift {
    readonly item: LiftItem;
    readonly width: number;
    readonly height: number;
    readonly grab: PointerPlace;
    readonly pointer: PointerPlace;
    /** Null until the core first answers, while the rows stand as they did. */
    readonly state: CarryState | null;
    /** The place room opens at, and how much, where the lift would land among a list's rows. */
    readonly gap: SidebarListGap | null;
    readonly room: number;
    readonly refusal: string | null;
}

type RowPositions = ReturnType<typeof SidebarLiftGeometry.layoutOf>;

/** A press on a row, and where the core holds and the window draws that row. */
interface LiftPress {
    readonly profileId: string;
    /** Takes its picks late when the press came upon a pick still waiting. */
    item: LiftItem;
    readonly row: CarryRow;
    /** Changes once the core moves the row. */
    readonly position: string;
    readonly start: PointerPlace;
}

interface CommittedLanding {
    readonly picture: SidebarLanding | null;
    readonly zone: DOMRect | null;
    readonly rowId: string;
    readonly rowIds: ReadonlySet<string>;
}

// #endregion

/**
 * A sidebar's lift, from one prepared selection to one typed drop. The core
 * says where it would land and what makes room; the lift draws it.
 */
export class SidebarLift implements PointerDragSource {
    // #region Static Variables

    /** Pointer travel that turns a press into a lift. */
    private static readonly distance = LiftDistance.around(4);
    /** Maximum time to leave the released lift on screen waiting for the core. */
    private static readonly dropWait = 1200;
    /** The band at each edge of the list that autoscrolls. */
    private static readonly scrollBand = 56;
    /** Scroll speed at the outer edge of the band, in pixels per frame. */
    private static readonly scrollStep = 14;

    // #endregion

    // #region Variables

    /** The window whose core prepares and places lifts. */
    private readonly session: Session;
    /** The sidebar projection used to validate the source. */
    private readonly sidebar: WindowSidebar;
    /** The selection that follows the prepared and placed lift. */
    private readonly selection: LiftSelection;
    /** Where the lift reaches: the window's sidebar, or every presented Space's card of the Space manager. */
    private readonly reach: SidebarLiftReach;
    private readonly pointer: PointerDrag;
    /** Where the core says the lift would land, step by step from where it was pressed. */
    private readonly aims: FrameAnswer<AimCarry>;
    /** Whether the pointer holds still, which opens the parts of a row too narrow for them. */
    private readonly rest: PointerRest;
    /** The latest press, whether or not it has lifted its row. */
    private pressed: LiftPress | null = null;
    /** The element around the pressed row whose rows the lift moves and which keeps the pointer. */
    private area: HTMLElement | null = null;
    /** The core’s prepared selection and targets, once `prepared` settles. */
    private plan: PreparedSidebarLift | null = null;
    private prepared: Promise<void> = Promise.resolve();
    private scene: SidebarLiftScene | null = null;
    /** Whether this lift sent its placement to the core. */
    private placing = false;
    private scrolling = 0;
    /** What the lift under way holds: the pages' pointer, the floating sidebar and the window's frame. */
    private holds: (() => void)[] = [];
    /** Rows temporarily moved aside for the provisional drop. */
    private roomy: HTMLElement[] = [];
    private beforePlacement: RowPositions | null = null;
    private previewLayer: HTMLElement | null = null;
    private landing: SidebarLanding | null = null;
    private landingRows: ReadonlySet<string> | null = null;

    /** Another button pressed during a lift puts it back. */
    public readonly otherButtonPutsBack = true;

    /** The lift as the sidebar and page row draw it. */
    public current = $state.raw<Lift | null>(null);

    /** The measured pin slot, retained until the lift hands off to the placed tile. */
    public pinSize = $state.raw<Pick<DOMRectReadOnly, "width" | "height"> | null>(null);

    /** The slot among the window's cards the lift would join, or null while it aims elsewhere. */
    public readonly splitIndex = $derived.by(() => {
        const lift = this.current;
        return lift?.refusal ? null : (lift?.state?.splitInsertion?.index ?? null);
    });

    private readonly roomProjection = $derived.by(() => {
        const { gap, room } = this.current ?? { gap: null, room: 0 };
        if (!gap || gap.section.isGrid) return null;
        return `${gap.spaceId ?? ""}/${gap.section.name}/${gap.folderId ?? ""}/${gap.beforeRowId ?? ""}/${room}`;
    });

    private readonly hiddenIds = $derived(new Set(this.current?.state?.layout?.hiddenIds.map(({ id }) => id)));

    /** What the rows are drawn from, which are measured again as it changes under a lift. */
    private readonly outline = $derived.by((): SidebarOutline | undefined => {
        void this.session.coreVersion;
        return this.reach.spansSpaces ? this.pressedSpace?.sidebar : this.sidebar.space?.sidebar;
    });

    /** The Space the latest press began in, which a gap naming no Space lies in, or null between lifts. */
    public get liftedSpaceId(): string | null {
        return this.pressed?.row.spaceId ?? null;
    }

    /** The Space the press began in, as the window holds it now, or undefined once it has gone from the sidebar's reach. */
    private get pressedSpace(): SpaceState | undefined {
        const { liftedSpaceId, reach, sidebar } = this;
        if (reach.spansSpaces) return this.presented(liftedSpaceId);
        return sidebar.space?.id === liftedSpaceId ? sidebar.space : undefined;
    }

    /** The mounted Space page whose rows this lift can move, or on the Space manager's board every card's. */
    private get shownPage(): Element | null {
        const { area, reach } = this;
        if (!area || reach.spansSpaces) return area;
        return area.querySelector(".space-page:not([aria-hidden])") ?? area;
    }

    /** What the core is asked: first what was pressed and where, and then each step from its last answer. */
    private get question(): AimCarry | null {
        const { pressed, current, plan, scene } = this;
        if (!pressed || !current || !plan || !scene) return null;
        const { item, row, start } = pressed;
        const previous = this.aims.current;
        return AimCarry({
            workspaceId: this.session.workspaceId,
            windowId: this.session.windowId,
            lift: {
                item: item.kind.opensList ? CarriedFolder({ folderId: item.id }) : CarriedTab({ tabId: item.id }),
                spaceId: row.spaceId,
                section: row.section,
                holder: null,
                arrangement: row.arrangement,
                picks: item.carried ? plan.picks : null,
                selection: plan.picks.selection,
                targets: plan.targets,
            },
            ...scene.read(),
            pointer: previous ? current.pointer : start,
            rests: this.rest.rests,
            previous,
        });
    }

    // #endregion

    // #region Constructors

    /** Binds the lift to one mounted sidebar and its selection, reaching as far as `reach` says. */
    public constructor(
        session: Session,
        sidebar: WindowSidebar,
        selection: LiftSelection,
        reach: SidebarLiftReach = SidebarLiftReach.sidebar,
    ) {
        this.session = session;
        this.sidebar = sidebar;
        this.selection = selection;
        this.reach = reach;
        this.aims = new FrameAnswer(session, () => this.question);
        this.rest = new PointerRest(() => this.aims.ask());
        this.pointer = new PointerDrag(this, SidebarLift.distance);

        $effect(() => {
            const state = this.aims.current;
            if (state) untrack(() => this.show(state));
        });
        $effect(() => {
            void this.roomProjection;
            const next = untrack(() => this.current);
            if (next) untrack(() => this.makeRoom(next));
        });
        $effect(() => {
            void session.coreVersion;
            untrack(() => {
                if (this.current && !this.placing && !this.sourceIsPresent()) this.pointer.cancel();
            });
        });
        $effect(() => {
            void this.outline;
            void sidebar.shownTabId;
            untrack(() => this.measureAgain());
        });
        $effect(() => () => {
            this.landing?.clear();
            this.rest.end();
        });
    }

    // #endregion

    // #region Actions - Pressing

    /** Whether `event` activates a row, rather than ending a lift. A key always does. */
    public activates(event: MouseEvent | KeyboardEvent): boolean {
        return this.pointer.activates(event);
    }

    /**
     * Prepares the pressed row's lift and reports whether it took the press.
     * `settling` answers the row with its picks, once a pick still waiting has its answer.
     */
    public press(
        item: LiftItem,
        event: PointerEvent & { currentTarget: HTMLElement },
        settling: Promise<LiftItem> | null = null,
    ): boolean {
        const { currentTarget: element } = event;
        const space = this.reach.spansSpaces ? this.presented(SidebarLiftReach.spaceOf(element)) : this.sidebar.space;
        if (!PointerDrag.takes(event) || !space) return false;
        this.pointer.cancel();
        const row = this.rowOf(space, item, element);
        // A row of a folder's preview stands outside the sidebar it is lifted into.
        const area = element.closest<HTMLElement>(this.reach.area) ?? this.sidebar.element;
        if (!row || !area) return false;
        if (this.roomy.length) this.makeRoom(null);
        this.landing?.clear();
        this.landing = null;
        this.pinSize = null;
        this.plan = null;
        this.area = area;
        this.pressed = {
            profileId: space.profileId,
            item,
            row,
            position: SidebarLift.positionOf(space, item),
            start: { x: event.clientX, y: event.clientY },
        };
        this.pointer.begin(event);
        this.prepared = settling ? this.settle(this.pressed, settling) : this.prepare(this.pressed);
        return true;
    }

    /** Gives `press` the picks its row belongs to once they are known, and then prepares it. */
    private async settle(press: LiftPress, settling: Promise<LiftItem>): Promise<void> {
        const item = await settling;
        if (this.pressed !== press) return;
        press.item = item;
        if (this.current) this.current = { ...this.current, item };
        await this.prepare(press);
    }

    /** Asks the core for the typed selection and where it can go. */
    private async prepare(press: LiftPress): Promise<void> {
        const { core, workspaceId, windowId } = this.session;
        const { id, kind } = press.item;
        const carried = this.current?.item.carried ?? press.item.carried;
        try {
            const plan = await core.query(
                PrepareSidebarLift({
                    workspaceId,
                    windowId,
                    spaceId: press.row.spaceId,
                    pressedRowId: id,
                    tabIds: carried?.tabIds ?? (kind.opensList ? [] : [id]),
                    folderIds: carried?.folderIds ?? (kind.opensList ? [id] : []),
                }),
            );
            if (this.pressed !== press) return;
            this.plan = plan;
            this.releasePins();
            this.aims.ask();
        } catch (error) {
            if (this.pressed === press) {
                const isLifted = this.current !== null;
                this.pointer.cancel();
                this.pressed = null;
                if (isLifted && error instanceof CoreRejection) this.tell(error.rejection);
            }
            if (!(error instanceof CoreRejection)) throw error;
        }
    }

    /** Leaves behind picks that the core excludes from the prepared selection. */
    private releasePins(): void {
        const { plan, current } = this;
        if (!plan?.releasedPinIds.length || !current) return;
        this.selection.releasePins(plan.releasedPinIds, plan.picks);
        const { carried } = current.item;
        if (!carried) return;
        const tabIds = carried.tabIds.filter((id) => !plan.releasedPinIds.includes(id));
        this.current = { ...current, item: { ...current.item, carried: { ...carried, tabIds } } };
    }

    // #endregion

    // #region Actions - Source

    /** A Space the window presents beside the one it shows while the Space manager shows (`Window.Presents`). */
    private presented(spaceId: string | null): SpaceState | undefined {
        const { state, workspaceId, windowId } = this.session;
        if (spaceId === null || !state.windows.get(windowId)?.showsSpaceManager) return undefined;
        return state.workspaces.get(workspaceId)?.spaces.get(spaceId);
    }

    /** Whether the core still holds the source in the same position. */
    private sourceIsPresent(): boolean {
        const { pressed, pressedSpace: space } = this;
        return (
            !!pressed &&
            !!space &&
            !SpaceAccess.shared.isLocked(this.session.core, space) &&
            SidebarLift.positionOf(space, pressed.item) === pressed.position
        );
    }

    /** The source’s place in its Space and the tab’s organization revision, or nothing for a row that has gone. */
    private static positionOf(space: SpaceState, { id }: LiftItem): string {
        const folder = space.folders.find((row) => row.id === id);
        if (folder) return [folder.location.name, folder.parentId].join();
        const tab = space.tabs.find((row) => row.id === id);
        return tab
            ? [tab.placement.name, tab.folderId, tab.splitGroupId, tab.positionModifiedAt?.getTime()].join()
            : "";
    }

    /** The row `item` as `element` draws it, or null for one that has gone. */
    private rowOf(space: SpaceState, { id, kind }: LiftItem, element: HTMLElement): CarryRow | null {
        const folder = space.folders.find((row) => row.id === id);
        const tab = space.tabs.find((row) => row.id === id);
        const placement = folder?.location ?? tab?.placement;
        if (!placement) return null;
        const axis = SidebarLiftAxis.of(element);
        return {
            key: { kind, id },
            spaceId: space.id,
            section: CarryTabsSection({ placement, folderId: folder?.parentId ?? tab?.folderId ?? null }),
            frame: SidebarLiftGeometry.frameOf(element),
            parent: null,
            scrollRegionId: null,
            shown: false,
            holder: null,
            arrangement: placement.isGrid ? axis.pins : axis.rows,
        };
    }

    private measure({ row }: LiftPress): void {
        if (this.area) this.scene = new SidebarLiftScene(this.area, this.reach, row, this.session.appearance);
    }

    /** Follows a change around the lifted row, which may offer other places to land. */
    private measureAgain(): void {
        const { pressed, current } = this;
        if (!pressed || !current || this.placing) return;
        this.measure(pressed);
        this.prepared = this.prepare(pressed);
    }

    // #endregion

    // #region Actions - Carrying

    public canLift(): boolean {
        return this.pressed !== null;
    }

    /** A page of the window may take the keyboard during a lift. The window's frame says when the window goes out of use. */
    public staysInUse(): boolean {
        return this.session.shell?.frame.active === true;
    }

    /** Lifts the pressed row. The sidebar keeps the pointer, as the row leaves its list. */
    public lift(_pressed: HTMLElement, start: PointerPlace): Element | null {
        const { pressed, area } = this;
        if (!pressed || !area || !this.sourceIsPresent()) return null;
        const before = SidebarLiftGeometry.drawnOf(this.shownPage);
        const { item, row } = pressed;
        const { frame } = row;
        const { shell } = this.session;
        this.holds.push(PointerHold.shared.take());
        const stopFrame = shell?.subscribeFrame(() => {
            if (!shell.frame.active) this.pointer.cancel();
        });
        if (stopFrame) this.holds.push(stopFrame);
        this.current = {
            item,
            width: frame.width,
            height: frame.height,
            grab: {
                x: Math.max(0, Math.min(1, (start.x - frame.x) / frame.width)),
                y: Math.max(0, Math.min(1, (start.y - frame.y) / frame.height)),
            },
            pointer: start,
            state: null,
            gap: null,
            room: 0,
            refusal: null,
        };
        this.releasePins();
        // The lists that hold nothing show while a lift may land in them, so they are drawn before all is measured.
        flushSync();
        this.measure(pressed);
        this.makeRoom(null, before);
        this.aims.ask();
        this.scrollOn();
        return area;
    }

    public follow(place: PointerPlace): void {
        const { current } = this;
        if (!current) return;
        this.current = { ...current, pointer: place };
        this.rest.follow(place);
        this.aims.ask();
        this.scrollOn();
    }

    public putBack(): void {
        this.finish(true);
    }

    /** Draws what the core answered. */
    private show(state: CarryState): void {
        const { current, pressed } = this;
        if (!current || !pressed || this.placing) return;
        // The first answer only takes hold of the row where it was pressed.
        if (state.pointer.x === pressed.start.x && state.pointer.y === pressed.start.y && !current.state) {
            this.aims.ask();
            return;
        }
        // The row leaves its list with the first room the core opens, and the rows around it glide.
        const before = current.state ? null : SidebarLiftGeometry.drawnOf(this.shownPage);
        this.current = {
            ...current,
            state,
            gap: SidebarLift.gapOf(state, pressed.row.spaceId),
            room: state.layout?.gapLength ?? 0,
            refusal: state.refusal ? this.message(state.refusal) : null,
        };
        if (before) void tick().then(() => this.current && this.makeRoom(this.current, before));
    }

    /** Where `state` opens room among a list's rows, naming its Space only where that is not `spaceId`. */
    private static gapOf(state: CarryState, spaceId: string): SidebarListGap | null {
        if (state.refusal) return null;
        for (const target of [state.gapTarget, state.target]) {
            if (!target || !("before" in target) || !("placement" in target.section)) continue;
            const { placement, folderId } = target.section;
            return SidebarListGap({
                section: placement,
                folderId,
                beforeRowId: target.before?.id ?? null,
                spaceId: target.spaceId === spaceId ? null : target.spaceId,
            });
        }
        return null;
    }

    // #endregion

    // #region Actions - Scrolling

    private scrollOn(): void {
        if (!this.scrolling) this.scrolling = requestAnimationFrame(() => this.scroll());
    }

    /** Scrolls the list a step while the pointer rests near its top or bottom edge. */
    private scroll(): void {
        this.scrolling = 0;
        const { current } = this;
        const list = current && this.scene?.listAt(current.pointer);
        if (!list) return;
        const { y } = current.pointer;
        const bounds = list.getBoundingClientRect();
        const top = SidebarLift.scrollBand - (y - bounds.top);
        const bottom = SidebarLift.scrollBand - (bounds.bottom - y);
        const depth = Math.max(top, bottom) / SidebarLift.scrollBand;
        if (depth <= 0) return;
        const previous = list.scrollTop;
        list.scrollTop += (top > bottom ? -1 : 1) * SidebarLift.scrollStep * Math.min(depth, 1);
        if (list.scrollTop === previous) return;
        this.aims.ask();
        this.scrollOn();
    }

    // #endregion

    // #region Actions - Dropping

    /** Places the lift where the core last says it lands, or gives it to the window it was let go over. */
    public async drop(): Promise<void> {
        const { pressed, current } = this;
        if (!pressed || !current) return;
        const { x, y } = current.pointer;
        if (x < 0 || x >= innerWidth || y < 0 || y >= innerHeight) {
            const { item, row, profileId, start } = pressed;
            const canDrop = this.sourceIsPresent();
            this.finish(true);
            if (canDrop)
                void new WindowTabDrop(this.session).place(item, row.spaceId, profileId, {
                    x,
                    y,
                    anchorX: start.x,
                    anchorY: start.y,
                });
            return;
        }
        cancelAnimationFrame(this.scrolling);
        this.rest.settle();
        const stays = PointerHold.sidebarDrop.take();
        // The pages take the pointer again while the core answers.
        this.release();
        this.holds.push(stays);
        const deadline = setTimeout(() => this.pointer.cancel(), SidebarLift.dropWait);
        let landing: CommittedLanding | undefined;
        try {
            const state = await this.lastAim();
            if (this.pressed !== pressed) return;
            if (state?.refusal) this.tell(state.refusal);
            if (state?.place && !state.refusal && this.sourceIsPresent())
                landing = await this.place(pressed, state, state.place);
        } catch (error: unknown) {
            if (!(error instanceof CoreRejection)) throw error;
            if (this.pressed === pressed) this.tell(error.rejection);
        } finally {
            clearTimeout(deadline);
            if (this.pressed === pressed) this.finish(!landing, landing);
        }
    }

    /** What the core says of where the pointer let go, however little it had answered by then. */
    private async lastAim(): Promise<CarryState | null> {
        await this.prepared;
        if (!this.aims.current) {
            this.aims.ask();
            await this.aims.final();
        }
        this.aims.ask();
        return this.aims.final();
    }

    /** Sends the landing to the core, and answers what it placed, unless the lift was put back meanwhile. */
    private async place(
        press: LiftPress,
        state: CarryState,
        destination: SidebarLandingPlace,
    ): Promise<CommittedLanding | undefined> {
        const { current, plan } = this;
        if (!current || !plan) return undefined;
        this.placing = true;
        const picture = state.splitInsertion ? null : this.captureLanding();
        const zone = this.joinFrame(state, destination);
        const { core, workspaceId, windowId } = this.session;
        const { id, carried } = current.item;
        // A batch updates the read model before Svelte moves the rows in the DOM.
        const stopFollowing = core.state.subscribe((_changes, updated) => {
            if (this.pressed === press && updated) this.beforePlacement = SidebarLiftGeometry.drawnOf(this.shownPage);
        });
        try {
            const changes = await core.send(
                PlaceSidebarLift({
                    workspaceId,
                    windowId,
                    spaceId: press.row.spaceId,
                    selection: plan.picks.selection,
                    destination,
                }),
            );
            if (this.pressed !== press) return undefined;
            const copies = new SidebarLiftCopies(workspaceId).collect(changes);
            const leftSpace = "spaceId" in destination && destination.spaceId !== null;
            if (carried) this.selection.landed({ leftSpace, selected: plan.picks, copies });
            const part = state.tabDrop?.parts[state.tabDrop.lit];
            const createdFolder = part?.makesFolder
                ? this.pressedSpace?.tabs.find((tab) => tab.id === part.tabId)?.folderId
                : undefined;
            const rowId = createdFolder ?? copies.get(id) ?? id;
            const rowIds = new Set([rowId]);
            if (!createdFolder && !zone && carried) {
                for (const tabId of carried.tabIds) rowIds.add(copies.get(tabId) ?? tabId);
                for (const folderId of carried.folderIds) rowIds.add(folderId);
            }
            return { picture, zone, rowId, rowIds };
        } finally {
            stopFollowing();
        }
    }

    /** The folder or Space button a landing goes into, measured before the core can change which Space is shown. */
    private joinFrame({ targetedFolderId }: CarryState, destination: SidebarLandingPlace): DOMRect | null {
        if (targetedFolderId) {
            const folder = SidebarLiftGeometry.landedRow(this.shownPage, targetedFolderId);
            return folder && SidebarLiftGeometry.resting(folder);
        }
        if (!("spaceId" in destination) || "section" in destination) return null;
        return this.area?.querySelector(`[data-space="${destination.spaceId}"]`)?.getBoundingClientRect() ?? null;
    }

    /** Reads the core’s notice for a refused lift. */
    private message(rejection: Rejection): string {
        return messageOfRejection(rejection) ?? ToastNotice.unavailable.text;
    }

    /** Posts the refusal once through the window’s notices. */
    private tell(rejection: Rejection): void {
        WindowNotices.shared.postFailure(this.message(rejection));
    }

    /** Puts the preview above the drawer, which translates and clips its own content. */
    public attachPreview(element: HTMLElement): () => void {
        this.previewLayer = element;
        const { area } = this;
        const host = area?.closest(".browser-window") ?? null;
        if (area && host) {
            const radius = getComputedStyle(area).getPropertyValue("--sidebar-layer-radius");
            element.style.setProperty("--sidebar-layer-radius", radius);
        }
        const detach = Portal.to(() => host)(element);
        return () => {
            detach?.();
            if (this.previewLayer === element) this.previewLayer = null;
        };
    }

    /** The lift uses the grid's actual provisional tile, including balanced or stretched rows. */
    public measurePinGap(element: HTMLElement): () => void {
        const measure = (): void => {
            const { width, height } = element.getBoundingClientRect();
            if (width && height) this.pinSize = { width, height };
        };
        measure();
        const observer = new ResizeObserver(measure);
        observer.observe(element);
        return () => observer.disconnect();
    }

    /** Whether the lift takes the row out of its list. Until the core first answers it stands where it did. */
    public hides(rowId: string): boolean {
        return this.hiddenIds.has(rowId);
    }

    /** Rows handed to the floating preview should bypass the ordinary collection motion. */
    public landsRow(rowId: string): boolean {
        return this.landingRows?.has(rowId) ?? false;
    }

    private captureLanding(): SidebarLanding | null {
        const preview = this.previewLayer?.querySelector<HTMLElement>(".lift-preview");
        const { area } = this;
        const host = area?.closest<HTMLElement>(".browser-window") ?? area;
        return preview && host ? new SidebarLanding(preview, host) : null;
    }

    /** Lets go of what the lift held. */
    private release(): void {
        for (const letGo of this.holds.splice(0)) letGo();
    }

    /** Ends the lift, its row going back or to where the core placed it. */
    private finish(returns: boolean, committed?: CommittedLanding): void {
        const lift = this.current;
        if (!lift) return;
        const before = (!returns && this.beforePlacement) || SidebarLiftGeometry.drawnOf(this.shownPage);
        const picture = committed?.picture ?? (returns && !Timed.reducesMotion() ? this.captureLanding() : null);
        const bounds = picture?.drawn();
        if (committed?.picture && !committed.zone) this.landingRows = committed.rowIds;
        cancelAnimationFrame(this.scrolling);
        this.scrolling = 0;
        this.beforePlacement = null;
        this.placing = false;
        this.plan = null;
        this.scene = null;
        this.pressed = null;
        this.current = null;
        this.rest.end();
        this.aims.end();
        this.release();
        const place = (): void => {
            // A sidebar that has gone has no rows to put back.
            if (this.pressed || !this.area?.isConnected) return;
            this.makeRoom(null, before);
            if (picture && bounds) this.land(picture, bounds, lift, committed);
        };
        if (committed) {
            // Lay out and cover the destination in the same turn that releases the lift.
            // Neither the old projection nor an uncovered destination is painted in between.
            try {
                flushSync();
                place();
            } finally {
                this.landingRows = null;
            }
            return;
        }
        void tick().then(place);
    }

    /** The preview takes the slot's frame, then gives the real row back to the pointer. */
    private land(picture: SidebarLanding, bounds: DOMRect, lift: Lift, committed?: CommittedLanding): void {
        const page = this.shownPage;
        const target = SidebarLiftGeometry.landedRow(page, committed?.rowId ?? lift.item.id);
        const zone = committed?.zone;
        const destination = zone ?? target?.getBoundingClientRect();
        if (!destination) return;
        const rows: HTMLElement[] = [];
        if (!zone) {
            for (const id of committed?.rowIds ?? [lift.item.id]) {
                const row = SidebarLiftGeometry.landedRow(page, id);
                if (!row) continue;
                rows.push(row.matches("[data-folder]") ? (row.closest<HTMLElement>(".folder-section") ?? row) : row);
            }
        }
        this.landing?.clear();
        this.landing = picture;
        picture.fly(
            bounds,
            destination,
            zone ? { x: lift.pointer.x - bounds.x, y: lift.pointer.y - bounds.y } : null,
            rows,
        );
    }

    // #endregion

    // #region Actions - Room

    /** Moves rows aside at the aim and resets all rows when the lift ends. */
    private makeRoom(next: Lift | null, before?: RowPositions): void {
        const gap = next?.gap;
        const page = gap ? this.scene?.pageOf(gap.spaceId ?? this.liftedSpaceId) : this.shownPage;
        const room = new Map<HTMLElement, number>();
        if (next && gap && page) {
            const list = [...page.querySelectorAll<HTMLElement>("[data-list-section]")].find(
                (element) =>
                    TabPlacement.named(element.dataset.listSection) === gap.section &&
                    (element.dataset.listFolder || null) === gap.folderId,
            );
            if (list && !gap.section.isGrid) {
                const rows = SidebarLiftGeometry.rowsOf(list);
                const anchor = rows.find((row) => row.dataset.row === gap.beforeRowId);
                const last = rows.at(-1);
                const axis = SidebarLiftAxis.of(list);
                const start = anchor
                    ? axis.start(SidebarLiftGeometry.resting(anchor))
                    : last
                      ? axis.end(SidebarLiftGeometry.resting(last)) + 1
                      : axis.end(list.getBoundingClientRect());
                for (const element of SidebarLiftGeometry.layoutOf(page).keys()) {
                    if (axis.start(SidebarLiftGeometry.resting(element)) >= start - 0.5) room.set(element, next.room);
                }
            }
        }
        const affected = new Set([...this.roomy, ...room.keys(), ...(before?.keys() ?? [])]);
        for (const element of affected) {
            if (!element.isConnected || element.offsetParent === null) continue;
            const rowId = element.dataset.motionTab ?? element.dataset.row;
            if (!next && rowId && this.landsRow(rowId)) {
                SidebarLiftGeometry.shift(element, 0);
                continue;
            }
            const drawn = before?.get(element);
            const slot = room.get(element) ?? 0;
            if (!drawn) SidebarLiftGeometry.shift(element, slot);
            else SidebarLiftGeometry.reflow(element, SidebarLiftAxis.of(element).start(drawn), slot);
        }
        this.roomy = [...room.keys()];
    }

    // #endregion
}
