import { untrack } from "svelte";

import {
    CreateSpace,
    type FolderState,
    JoinSpaceGroupChoice,
    messageOfRejection,
    ReorderSpaces,
    SetupLabel,
    type SpaceCardAim,
    SpaceMenuAction,
    SpaceMenuChoice,
    SpaceSettingsMenu,
    type SpaceState,
    type TabState,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";
import { entranceScale, motion } from "@crest/design";

import { Timed } from "../../animation/Timed";
import { BrandColorStyle } from "../../appearance/BrandColorStyle";
import type { Session } from "../../Session";
import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
import type { HeldModifiers } from "../../shell/HeldModifiers.svelte";
import type { WindowQuestions } from "../../shell/questions/WindowQuestions.svelte";
import { SidebarInput } from "../../shell/Sidebar/SidebarInput.svelte";
import type { Lift } from "../../shell/Sidebar/SidebarLift.svelte";
import { SidebarLiftReach } from "../../shell/Sidebar/SidebarLiftReach";
import { SidebarMenus } from "../../shell/Sidebar/SidebarMenus";
import { WindowSidebar } from "../../shell/Sidebar/WindowSidebar.svelte";
import type { WindowContents } from "../../shell/WindowContents.svelte";
import { SpaceAccess } from "../../spaces/SpaceAccess";
import type { SpaceQuestions } from "../../spaces/SpaceQuestions.svelte";
import { WindowNotices } from "../../WindowNotices";
import type { SpaceBoardSidebarSource } from "./SpaceBoardCardSidebar.svelte";
import { type CarryingBoard, SpaceBoardDrag } from "./SpaceBoardDrag.svelte";
import { SpaceBoardMetrics } from "./SpaceBoardMetrics";
import { SpaceBoardPace } from "./SpaceBoardPace";
import type { SpaceBoardState } from "./SpaceBoardState.svelte";
import { SpaceBoardTrays } from "./SpaceBoardTrays";

// #region Types

/** What the board reads of the window it lies over. */
export interface SpaceBoardSource {
    readonly session: Session;
    readonly state: SpaceBoardState;
    /** The workspace's Spaces in their order, as the window keeps them. */
    readonly spaces: readonly SpaceState[];
    readonly shownTabs: ReadonlyMap<string, string>;
    readonly pagesByTab: ReadonlyMap<string, string>;
    /** The window's sidebar width, which every card takes. */
    readonly sidebarWidth: number;
    /** The window's own view, which recedes under the board. */
    readonly windowRoot: HTMLElement | null;
    /** Whether a page still fills the screen. */
    readonly pageFillsScreen: boolean;
    /** The window's menus, which the core answers. */
    readonly menus: CoreMenuPresenter;
    readonly contents: WindowContents;
    readonly modifiers: HeldModifiers;
    readonly questions: WindowQuestions;
    readonly spaceQuestions: SpaceQuestions;
    /** Gives the keys back to what the window shows, as the board goes. */
    restoreFocus(): void;
    /** The accent a card of `space` takes: the device's chosen accent, else the Space's own. */
    spaceAccent(space: SpaceState): string;
}

// #endregion

/**
 * The Space manager's board, as the Mac's `BrowserSpaceBoard` and the parts
 * of `BrowserSpaceManager` that move the window: every Space of the
 * workspace as a card, side by side in the Spaces' order, with a card at the
 * end that adds one. Each card is the Space's page of the sidebar, drawn by
 * the board's own sidebar, menus and lift (`SidebarLiftReach.board`), so a
 * tab or folder drags within its card or onto another Space's, and a card
 * drags to a new place in the order, into a group or out of one
 * (`SpaceBoardDrag`). As the board comes in, the window's own view shrinks
 * away under it while the cards slide in from the trailing edge; a Space's
 * settings open beside its card, which slides to the board's first place as
 * the others drop away below.
 */
export class SpaceBoardModel implements SpaceBoardSidebarSource, CarryingBoard {
    // #region Static Variables

    /** Where a carried card stacks: above every card lying in its place. */
    private static readonly carriedLayer = 1000;

    /** The elements of the window's view that never recede: the board, the title bar's buttons and the fullscreen notice. */
    private static readonly staying = ".space-board, .title-bar, .fullscreen-disclosure";

    // #endregion

    // #region Variables

    private readonly source: SpaceBoardSource;
    private edgeScroll: ReturnType<typeof setInterval> | null = null;
    private readonly receding = new Map<HTMLElement, { readonly animation: Animation; readonly origin: string }>();
    private readonly inerted = new Map<HTMLElement, boolean>();

    /** Whether the board came while a page filled the screen, and takes the keys once that page is back in its place. */
    private waitsForPage = false;

    /** The board's own sidebar, apart from the window's: its rows' elements, renames and selection. */
    public readonly owner: WindowSidebar;

    /** The menus the cards' rows open. */
    public readonly menus: SidebarMenus;

    /** The cards' presses and lift, which reaches every presented Space's card. */
    public readonly input: SidebarInput;

    /** The card carried along the board. */
    public readonly drag: SpaceBoardDrag;

    /** The board's scrolling area. */
    public scroller = $state<HTMLElement | null>(null);

    /** How wide and tall the board's scrolling area is. */
    public width = $state(0);
    public height = $state(0);

    /** How far the board is scrolled. */
    public scroll = $state(0);

    /** The order a card let go of left the Spaces in, until the core has it. */
    private heldOrder = $state.raw<readonly string[] | null>(null);

    /** Where each card's list was scrolled to, kept from one opening of the board to the next. */
    public readonly scrollPositions = new Map<string, number>();

    public get session(): Session {
        return this.source.session;
    }

    public get state(): SpaceBoardState {
        return this.source.state;
    }

    public get pagesByTab(): ReadonlyMap<string, string> {
        return this.source.pagesByTab;
    }

    public get shownTabs(): ReadonlyMap<string, string> {
        return this.source.shownTabs;
    }

    /** The window's menus. */
    public get windowMenus(): CoreMenuPresenter {
        return this.source.menus;
    }

    /** How fast the Space manager comes and goes, its cards' slide and its crossfade alike. */
    public get pace(): SpaceBoardPace {
        return this.state.pace;
    }

    /** A card's width: the window's sidebar's. */
    public get cardWidth(): number {
        return this.source.sidebarWidth;
    }

    /** A card's height: the board's, less its margins. */
    public get cardHeight(): number {
        return Math.max(0, this.height - 2 * SpaceBoardMetrics.margin);
    }

    /** How far apart one card's place is from the next's. */
    public get stride(): number {
        return this.cardWidth + SpaceBoardMetrics.gap;
    }

    /** How wide the cards lie, the one that adds a Space too, with the board's margins. */
    public get contentWidth(): number {
        return (this.ordered.length + 1) * this.stride - SpaceBoardMetrics.gap + 2 * SpaceBoardMetrics.margin;
    }

    /** How far the board scrolls at most. */
    private get end(): number {
        return Math.max(0, this.contentWidth - this.width);
    }

    /** Whether a Space may be added: never in a workspace kept for the moment only (Mac `isTemporaryWorkspace`). */
    public get addsSpaces(): boolean {
        return this.workspace?.kind.keepsFile ?? false;
    }

    /** Whether a card may be picked up: not while a Space's settings show, nor while a row is lifted. */
    public get carriesCards(): boolean {
        return !this.isEditing && this.lift === null;
    }

    /** Whether a Space's settings show beside its card. */
    public get isEditing(): boolean {
        return this.edited !== null;
    }

    /** What the board's lift carries, or null between lifts. */
    public get lift(): Lift | null {
        return this.input.drag.current;
    }

    /** The tab the board's lift carries, from whichever card it was lifted. */
    public get liftedTab(): TabState | undefined {
        const lift = this.lift;
        if (!lift || lift.item.kind.opensList) return undefined;
        return this.liftedSpace?.tabs.find((tab) => tab.id === lift.item.id);
    }

    /** The folder the board's lift carries, from whichever card it was lifted. */
    public get liftedFolder(): FolderState | undefined {
        const lift = this.lift;
        if (!lift?.item.kind.opensList) return undefined;
        return this.liftedSpace?.folders.find((folder) => folder.id === lift.item.id);
    }

    /** The live page of the tab the board's lift carries, or null. */
    public get liftedPageId(): string | null {
        const tab = this.liftedTab;
        return tab ? (this.pagesByTab.get(tab.id) ?? null) : null;
    }

    /** How large the board's ground stands: grown in while it covers the window, else shrunk away, but where motion is reduced. */
    public get groundScale(): number {
        return this.state.covers || this.pace.reducesMotion ? 1 : entranceScale;
    }

    /** How the cards show: there at once as the Space manager comes in, fading with the crossfade as it goes. */
    public get boardFade(): string {
        return this.state.showsBoard ? "none" : SpaceBoardPace.transition(["opacity"], this.pace.crossfade);
    }

    /** Where the card that adds a Space stands: after the last Space's. */
    public get endPlace(): number {
        return SpaceBoardMetrics.margin + this.ordered.length * this.stride;
    }

    /** Where the card that adds a Space stacks: under every Space's card. */
    public get endLayer(): number {
        return -2 * this.ordered.length;
    }

    /**
     * How the card under a group grows and shrinks as a Space joins it or
     * leaves, or only fades where motion is reduced.
     */
    public get trayTransition(): string {
        if (this.pace.reducesMotion) return SpaceBoardPace.transition(["opacity"], motion.reducedMotionFade);
        return [
            SpaceBoardPace.transition(["width"], motion.collection),
            SpaceBoardPace.transition(["opacity"], motion.spaceManagerFocus),
        ].join(", ");
    }

    /** The Space whose card the lift under way began in. */
    private get liftedSpace(): SpaceState | undefined {
        const spaceId = this.input.drag.liftedSpaceId;
        return this.spaces.find((space) => space.id === spaceId);
    }

    /** The workspace whose Spaces the board shows. */
    private readonly workspace = $derived(this.session.state.workspaces.get(this.session.workspaceId));

    /** The Spaces the board shows, as the window keeps them: every one not being deleted, as the Mac's `availableSpaces`. */
    private readonly spaces = $derived.by(() => this.source.spaces.filter((space) => !space.isDeleting));

    /** The groups of the Spaces the board shows, each primary then its Sub-Spaces. */
    public readonly groups = $derived.by(() => {
        const shown = new Set(this.spaces.map((space) => space.id));
        return (this.workspace?.spaceGroups ?? [])
            .map((group) => group.members.map((member) => member.spaceId).filter((spaceId) => shown.has(spaceId)))
            .filter((group) => group.length > 0);
    });

    /** The order the board lays the cards out in: the carried card's, the order let go of, or the window's. */
    public readonly order = $derived.by(
        () => this.drag.order ?? this.heldOrder ?? this.spaces.map((space) => space.id),
    );

    /** The Spaces in the order the board lays them out. */
    public readonly ordered = $derived.by(() => {
        const byId = new Map(this.spaces.map((space) => [space.id, space]));
        const ordered = this.order.flatMap((id) => byId.get(id) ?? []);
        // A Space the order leaves out, such as one just added, still takes a card.
        return [...ordered, ...this.spaces.filter((space) => !this.order.includes(space.id))];
    });

    /** The cards lying on a group's card, as the board lays them out now. */
    public readonly trays = $derived.by(
        () =>
            new SpaceBoardTrays(
                this.groups,
                this.drag,
                this.ordered.map((space) => space.id),
            ),
    );

    /** The Space whose settings show beside its card, while it is on the board. */
    public readonly edited = $derived.by(() => {
        const id = this.state.editedSpaceId;
        return id === null ? null : (this.ordered.find((space) => space.id === id) ?? null);
    });

    /** The place of the card whose settings show, or null. */
    private readonly editedIndex = $derived.by(() => {
        const edited = this.edited;
        return edited ? this.ordered.indexOf(edited) : null;
    });

    // #endregion

    // #region Constructors

    /** The board over the window `source` describes, with its own sidebar, menus and lift. */
    public constructor(source: SpaceBoardSource) {
        this.source = source;
        const session = untrack(() => source.session);
        this.owner = new WindowSidebar(
            session,
            untrack(() => source.contents),
            untrack(() => source.modifiers),
            untrack(() => source.questions),
            SidebarLiftReach.board,
        );
        this.menus = new SidebarMenus(
            session,
            this.owner,
            untrack(() => source.menus),
        );
        this.input = new SidebarInput(session, this.owner, this.menus, SidebarLiftReach.board);
        this.drag = new SpaceBoardDrag(this);
        const state = untrack(() => source.state);
        state.sidebar = this.owner;
        state.drag = this.drag;
        $effect(() => {
            const { covers } = this.state;
            untrack(() => this.recede(covers));
        });
        $effect(() => {
            const presented = this.state.isPresented;
            const isUnseen = presented && this.source.pageFillsScreen;
            untrack(() => {
                // Under a page that fills the screen the board can't take the keys, and that page would keep them once it
                // is back in its place, unless it has the focus here for the board to take them from.
                if (isUnseen || this.waitsForPage) this.source.restoreFocus();
                this.waitsForPage = isUnseen;
                if (isUnseen) return;
                if (presented) this.takeKeys();
                else this.letGo();
            });
        });
        $effect(() => {
            const carries = this.drag.isCarrying || this.lift !== null;
            untrack(() => this.scrollAtEdges(carries));
        });
        $effect(() => () => {
            this.letGo();
            this.scrollAtEdges(false);
            if (state.sidebar === this.owner) state.sidebar = null;
            if (state.drag === this.drag) state.drag = null;
        });
    }

    // #endregion

    // #region Actions - Cards

    /** `properties` moving with the crossfade between the window and the Space manager. */
    public crossfade(properties: readonly string[]): string {
        return SpaceBoardPace.transition(properties, this.pace.crossfade);
    }

    /** How far the card at `index` stands along the board, the carried card where the pointer has taken it. */
    public place(index: number, spaceId: string): number {
        return SpaceBoardMetrics.margin + index * this.stride + (this.drag.offset(spaceId) ?? 0);
    }

    /**
     * How the card's place moves: with the pointer while carried, else on the
     * collection's spring as the order changes, or at once where motion is
     * reduced.
     */
    public placeTransition(spaceId: string): string {
        if (this.drag.carried.includes(spaceId) || this.pace.reducesMotion) return "none";
        return SpaceBoardPace.transition(["transform"], motion.collection);
    }

    /** Where the card of `spaceId` stacks: carried or settling above every card, the edited one above the rest. */
    public layer(index: number, spaceId: string): number {
        if (this.drag.isRaised(spaceId)) return SpaceBoardModel.carriedLayer;
        if (index === this.editedIndex) return 2;
        // Layers are whole: a Sub-Space lies half a layer above its primary.
        return Math.round(this.trays.restingLayer(spaceId) * 2);
    }

    /**
     * How far the card at `index` stands from its place as the cards are
     * dealt (`BrowserSpaceBoardDealPath`): stacked wholly past the board's
     * trailing edge, its shadow too, until dealt; in place where the cards lie
     * there from the start.
     */
    public dealOffset(index: number): number {
        const pace = this.pace;
        if (this.state.covers || pace.isInstant || pace.reducesMotion) return 0;
        const slot = SpaceBoardMetrics.margin + index * this.stride;
        return Math.max(this.width - slot, 0) + SpaceBoardMetrics.dealClearance;
    }

    /** Whether the card at `index` shows as dealt: always, but for a fade where motion is reduced. */
    public dealOpacity(): number {
        return this.state.covers || !this.pace.reducesMotion ? 1 : 0;
    }

    /**
     * How the card at `index` slides (`BrowserSpaceBoardDeal`): in, after the
     * card before it, at the person's pace, or out with the crossfade.
     */
    public dealTransition(index: number): string {
        const pace = this.pace;
        const timing = this.state.covers
            ? pace.paced({ ...motion.spaceBoardDeal, delay: index * motion.spaceBoardDealStagger })
            : pace.crossfade;
        return SpaceBoardPace.transition(["translate", "opacity"], timing);
    }

    /**
     * How the card at `index` stands while a Space's settings show
     * (`BrowserSpaceBoardFocusPath`): that card in the board's first place,
     * wherever the board was scrolled, and every other dropped below the
     * board, or fading where it stands where motion is reduced.
     */
    public focusOffset(index: number): string {
        const edited = this.editedIndex;
        if (edited === null) return "0px 0px";
        if (index === edited) return `${this.scroll - index * this.stride}px 0px`;
        return this.pace.reducesMotion ? "0px 0px" : `0px ${this.height}px`;
    }

    /** Whether the card at `index` dropped away below the board for another Space's settings. */
    public isAway(index: number): boolean {
        const edited = this.editedIndex;
        return edited !== null && index !== edited;
    }

    /**
     * How the card at `index` moves for a Space's settings, nearer cards
     * dropping away first, or only fades where motion is reduced.
     */
    public focusTransition(index: number): string {
        if (this.pace.reducesMotion) return SpaceBoardPace.transition(["opacity"], motion.reducedMotionFade);
        const edited = this.editedIndex;
        const delay =
            edited !== null && index !== edited ? (Math.abs(index - edited) - 1) * motion.spaceBoardDealStagger : 0;
        return SpaceBoardPace.transition(["translate", "opacity"], { ...motion.spaceManagerFocus, delay });
    }

    /**
     * How wide the card under a group of `members` Spaces is (Mac
     * `BrowserSpaceBoardGroupTray`): across its cards, standing out past them
     * by its padding on every side.
     */
    public trayWidth(members: number): number {
        return members * this.stride - SpaceBoardMetrics.gap + 2 * SpaceBoardMetrics.groupTrayPadding;
    }

    /**
     * The rim of the card under the group `space` leads, in its colour as far
     * as a carried Sub-Space is pulled past the group, or all the way where a
     * carried Space would join it.
     */
    public trayRim(space: SpaceState): string {
        return BrandColorStyle.css(this.session.paints.of(space).primary, this.trays.strain(space.id, this.drag));
    }

    /** The accent a card's rows take, as the window's chrome takes its Space's. */
    public accent(space: SpaceState): string {
        return this.source.spaceAccent(space);
    }

    /** Whether the card of `spaceId` is locked, which shows blurred under the prompt to unlock it and takes no drops. */
    public isLocked(space: SpaceState): boolean {
        this.session.coreVersion;
        return SpaceAccess.shared.isLocked(this.session.core, space);
    }

    /** Whether a card's ink reads light over its Space's look. */
    public readsLight(space: SpaceState): boolean {
        return this.session.paints.toneOf(space).readsLight;
    }

    // #endregion

    // #region Actions - Foot

    /** Whether the Space can be deleted from its card: never the last one. */
    public canDelete(): boolean {
        return this.spaces.length > 1;
    }

    /** Asks to delete the Space, as the core's confirmation describes, before it goes with its data. */
    public deleteSpace(spaceId: string): void {
        if (!this.canDelete()) return;
        this.windowMenus.choose(
            SpaceMenuChoice({ workspaceId: this.session.workspaceId, spaceId, action: SpaceMenuAction.delete }),
        );
    }

    /** Shows the Space's settings beside its card. */
    public openSettings(spaceId: string): void {
        this.state.edit(spaceId);
    }

    /** Offers everything Settings offers for the Space, as its row in Settings does (`SpaceSettingsMenu`), while it's unlocked. */
    public footMenu(spaceId: string, locked: boolean, event: MouseEvent): void {
        event.preventDefault();
        if (locked) return;
        const { workspaceId, windowId } = this.session;
        this.windowMenus.openAt(event, SpaceSettingsMenu({ workspaceId, windowId, spaceId }));
    }

    /** Adds a Space, which the window then shows, and opens its settings beside its card to name it. */
    public async addSpace(): Promise<void> {
        if (!this.addsSpaces) return;
        const { workspaceId, windowId } = this.session;
        const spaceId = crypto.randomUUID();
        try {
            await this.session.core.send(CreateSpace({ workspaceId, windowId, spaceId }));
        } catch (error: unknown) {
            this.fail(error);
            return;
        }
        this.state.editNew(spaceId);
    }

    // #endregion

    // #region Actions - Carrying

    /**
     * A press on a card, which carries it once the pointer moves farther than a
     * row's lift needs. A press on a row, or on a control, is theirs.
     */
    public pressCard(event: PointerEvent & { currentTarget: HTMLElement }): void {
        const target = event.target instanceof Element ? event.target : null;
        if (target?.closest("[data-row], button, input, textarea, select, a, [role='button']")) return;
        this.drag.pressCard(event);
    }

    /** A press on a card's grabber, which picks the card up at once, and is the grabber's alone. */
    public pressGrabber(event: PointerEvent & { currentTarget: HTMLElement }): void {
        event.stopPropagation();
        this.drag.pressGrabber(event);
    }

    /** Takes how far the board has scrolled. */
    public scrolled(): void {
        this.scroll = this.scroller?.scrollLeft ?? 0;
        this.drag.scrolled();
    }

    /**
     * Does what a card let go of leaves to do (Mac `BrowserSpaceBoardActions.commit`):
     * puts the Spaces in the order it left them, asking first to join the
     * group, or to separate the Sub-Space, where the core says so, and ordering
     * them once the person agrees.
     */
    public land(spaceId: string, { order, joins, separates }: SpaceCardAim): void {
        const { workspaceId } = this.session;
        const all = this.workspace?.order ?? [];
        // The core orders every Space, those the board leaves out too.
        const spaceIds = [...order, ...all.filter((id) => !order.includes(id))];
        const reorder = ReorderSpaces({ workspaceId, spaceIds });
        if (joins !== null) {
            this.source.spaceQuestions.follow(spaceId, reorder);
            this.windowMenus.choose(JoinSpaceGroupChoice({ workspaceId, spaceId, primaryId: joins }));
            return;
        }
        if (separates) {
            this.source.spaceQuestions.follow(spaceId, reorder);
            this.windowMenus.choose(
                SpaceMenuChoice({ workspaceId, spaceId, action: SpaceMenuAction.separateFromPrimary }),
            );
            return;
        }
        this.heldOrder = order;
        void this.session.core
            .send(reorder)
            .catch((error: unknown) => this.fail(error))
            .finally(() => {
                this.heldOrder = null;
            });
    }

    private fail(error: unknown): void {
        const message = error instanceof CoreRejection ? messageOfRejection(error.rejection) : null;
        WindowNotices.shared.postFailure(message ?? SetupLabel.unexplained.text);
    }

    // #endregion

    // #region Actions - Scrolling

    /**
     * Scrolls the board sideways for a sideways scroll over it (Mac
     * `BrowserSpaceBoardWheel`): a touchpad's swipe, a tilted wheel, or a
     * wheel with Shift held, which Windows turns sideways. An up or down
     * scroll stays with the card's list under the pointer.
     */
    public takeWheel(element: HTMLElement): () => void {
        const listener = (event: WheelEvent): void => {
            if (this.isEditing || !this.state.isPresented || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;
            const lines = event.deltaMode === WheelEvent.DOM_DELTA_LINE;
            const distance = lines ? event.deltaX * SpaceBoardMetrics.wheelLineDistance : event.deltaX;
            event.preventDefault();
            element.scrollLeft = Math.min(this.end, Math.max(0, element.scrollLeft + distance));
        };
        element.addEventListener("wheel", listener, { passive: false });
        return () => element.removeEventListener("wheel", listener);
    }

    /** Scrolls the board while something carried across it stays near one of its edges, faster the nearer it is. */
    private scrollAtEdges(carries: boolean): void {
        if (this.edgeScroll !== null) clearInterval(this.edgeScroll);
        this.edgeScroll = null;
        if (!carries) return;
        this.edgeScroll = setInterval(() => {
            const scroller = this.scroller;
            const x = this.drag.isCarrying ? this.drag.location : this.lift?.pointer.x;
            if (!scroller || x == null) return;
            const frame = scroller.getBoundingClientRect();
            const zone = SpaceBoardMetrics.edgeScrollZone;
            const depth =
                x < frame.left + zone
                    ? -Math.min(1, (frame.left + zone - x) / zone)
                    : x > frame.right - zone
                      ? Math.min(1, (x - frame.right + zone) / zone)
                      : 0;
            if (depth !== 0)
                scroller.scrollLeft = Math.max(0, scroller.scrollLeft + depth * SpaceBoardMetrics.edgeScrollStep);
        }, SpaceBoardMetrics.edgeScrollInterval);
    }

    // #endregion

    // #region Actions - Window

    /**
     * Shrinks the window's own view away as the board's ground grows in over
     * it, or grows it back as the board goes (`BrowserSpaceManagerRecede`),
     * each part about the window's centre, on the crossfade, drawn alone so
     * nothing in it lays itself out again. Where motion is reduced it only
     * fades under the ground.
     */
    private recede(covers: boolean): void {
        const root = this.source.windowRoot;
        if (!root || (!covers && this.receding.size === 0)) return;
        const timing = this.pace.crossfade;
        const scale = covers && !this.pace.reducesMotion ? entranceScale : 1;
        // At the quickest pace the parts take their size at once.
        const { duration, delay, css } = timing ? Timed.of(timing) : { duration: 0, delay: 0, css: "linear" };
        const window = root.getBoundingClientRect();
        const centre = { x: window.left + window.width / 2, y: window.top + window.height / 2 };
        for (const element of this.windowParts(root)) {
            const running = this.receding.get(element);
            // A part not yet scaled reads "none", which parses as no number.
            const from = Number.parseFloat(getComputedStyle(element).scale);
            running?.animation.cancel();
            const box = element.getBoundingClientRect();
            const origin = running?.origin ?? element.style.transformOrigin;
            element.style.transformOrigin = `${centre.x - box.left}px ${centre.y - box.top}px`;
            const animation = element.animate([{ scale: `${Number.isNaN(from) ? 1 : from}` }, { scale: `${scale}` }], {
                duration,
                delay,
                easing: css,
                fill: "forwards",
            });
            this.receding.set(element, { animation, origin });
        }
    }

    /** The parts of the window's view that recede: everything but the board, and the title bar but its buttons. */
    private windowParts(root: HTMLElement): HTMLElement[] {
        const parts = [...root.children, ...(root.querySelector(":scope > .title-bar")?.children ?? [])];
        return parts.filter(
            (element): element is HTMLElement =>
                element instanceof HTMLElement &&
                !element.matches(SpaceBoardModel.staying) &&
                !element.matches(".title-bar-controls") &&
                // A part drawn as its children only, which has no box of its own, draws nothing to scale.
                element.getClientRects().length > 0,
        );
    }

    /** Puts the window's own view out of reach under the board, and takes the keys from the page it covers. */
    private takeKeys(): void {
        const root = this.source.windowRoot;
        if (root) {
            for (const element of this.windowParts(root)) {
                if (!this.inerted.has(element)) this.inerted.set(element, element.inert);
                element.inert = true;
            }
        }
        this.state.element?.focus({ preventScroll: true });
    }

    /** Lets go of whatever the board carries, gives the window's view back, and the keys to what it shows. */
    private letGo(): void {
        this.drag.cancel();
        for (const [element, { animation, origin }] of this.receding) {
            animation.cancel();
            element.style.transformOrigin = origin;
        }
        this.receding.clear();
        const restores = this.inerted.size > 0;
        for (const [element, inert] of this.inerted) element.inert = inert;
        this.inerted.clear();
        if (restores) this.source.restoreFocus();
    }

    // #endregion
}
