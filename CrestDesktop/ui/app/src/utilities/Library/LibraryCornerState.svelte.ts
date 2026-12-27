import { tick, untrack } from "svelte";

import {
    AcknowledgeDownload,
    DesignSpacing,
    type DownloadBadgeState,
    DownloadDestination,
    type DownloadRowPresentation,
    type DownloadState,
    LayoutEdge,
    UtilitySurface,
} from "@crest/contracts";
import { motion as tokens } from "@crest/design";

import type { Timing } from "../../animation/MotionTypes";
import { Timed } from "../../animation/Timed";
import type { Downloads } from "../../Downloads.svelte";
import type { Session } from "../../Session";
import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
import { DownloadRowMenus } from "../../shell/DownloadsPanel/DownloadRowMenus";
import { SpaceAccess } from "../../spaces/SpaceAccess";
import type { UtilityPresentation } from "../UtilityPresentation.svelte";
import { BadgeAppearance } from "./BadgeAppearance";
import { DownloadFilesOnDisk } from "./DownloadFilesOnDisk.svelte";
import type { DownloadHand } from "./DownloadPickUp.svelte";
import { DownloadThumbnailStyle } from "./DownloadThumbnailStyle";
import { LibraryFlyoutPresentation } from "./LibraryFlyoutPresentation.svelte";

// #region Types

interface LibraryCornerSource {
    /** The window's downloads, which draw the files' pictures; none in development. */
    readonly downloads: Downloads | null;
}

/** How a file under the top one lies on the pile: turned aside and set off, so the pile shows each edge. */
interface PileLie {
    readonly angle: number;
    readonly x: number;
    readonly y: number;
}

/** What last moved the pile, whose motion its files follow. */
interface PileMoment {
    readonly risen: boolean;
    readonly files: string;
    readonly pressed: string | null;
    readonly raised: boolean;
}

// #endregion

/**
 * The Library button's corner, as the Mac's `BrowserSidebarLibraryCorner`,
 * `BrowserSidebarLibraryStack` and `BrowserSidebarLibraryCornerLayer` share
 * it: the shown Space's new files it piles up over the button, newest first,
 * the downloads its list shows, the piled files first, as the core picks
 * them (`DownloadBadgeState`), and the badge counting the new downloads the
 * pile does not show. A file moved or deleted since it finished never lies on
 * the pile (`DownloadFilesOnDisk`). A locked Space offers none, so its badge
 * counts them all.
 *
 * Opening a file from the corner, or handing it on, marks that file alone as
 * seen (`AcknowledgeDownload`), so the next new file comes to the top of the
 * pile. Each piled file is one picture wherever it goes: it rises out of the
 * pile into its row as the list opens, growing and straightening, and
 * settles back as the list closes. Each file and row is drawn from the row
 * its download's latest change carried.
 */
export class LibraryCornerState {
    // #region Static Variables

    /** The most the badge counts, as the core caps it. */
    private static readonly maximumBadgeCount = 99;

    /** How large a piled file lies: nearly as large as the button it lies on, so a photo or a page reads at a glance. */
    private static readonly pileSize = 28;

    /** How much the top file rises to the pointer resting on the button. */
    private static readonly raisedScale = 1.08;

    private static readonly underneath: readonly PileLie[] = [
        { angle: -11, x: -3, y: -1 },
        { angle: 10, x: 3, y: -2 },
    ];

    /** The room between the list and the button it stands above. */
    private static readonly gap = DesignSpacing.extraSmall.points;

    /** The room between the list's edge and its rows, as a sidebar layer holds its rows. */
    private static readonly inset = DesignSpacing.extraSmall.points;

    /** How far the list's edges lie in from the sidebar's, as its other layers do. */
    private static readonly margin = DesignSpacing.small.points;

    /** How wide the list is where no sidebar gives it its width: a standard sidebar's layers. */
    private static readonly listWidth = LayoutEdge.standardSideWidth - 2 * LibraryCornerState.margin;

    /** The badge's return once the files have settled back onto the pile. */
    private static readonly badgeReturn = {
        ...tokens.utilityFanReveal,
        delay: tokens.utilityFanReveal.visualDuration / 2,
    };

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly presentation: UtilityPresentation;
    private readonly menus: CoreMenuPresenter;
    private readonly source: LibraryCornerSource;
    private readonly filesOnDisk: DownloadFilesOnDisk;
    private readonly placeElements = new Map<string, HTMLElement>();
    private readonly pictureElements = new Map<string, HTMLElement>();
    private layer: HTMLElement | null = null;
    private list: HTMLElement | null = null;
    private measuring = false;
    private moment: PileMoment | null = null;
    private frame = $state.raw<DOMRectReadOnly | null>(null);
    private room = $state(0);
    private roomAcross = $state(0);
    private nearRowHeight = $state(0);
    /** Whether the corner lies over the whole window, its button in a bar, rather than over the sidebar. */
    private spansWindow = $state(false);
    private measuredPlaces = $state.raw<ReadonlyMap<string, DOMRectReadOnly>>(new Map());

    /** Whether the list of recent downloads shows, and what the hand is doing with the corner's files. */
    public readonly flyout = new LibraryFlyoutPresentation();

    private readonly isLocked = $derived.by(() => {
        const space = this.presentation.space;
        return space !== null && SpaceAccess.shared.isLocked(this.session.core, space);
    });

    /** The new files the core would pile up, newest first. */
    private readonly unseenIds: readonly string[] = $derived.by(() =>
        this.isLocked ? [] : (this.presentation.badge?.stackedIds ?? []),
    );

    /** The new files on the pile: those still where they were saved. */
    private readonly stackedIds: readonly string[] = $derived.by(() => this.filesOnDisk.present(this.unseenIds));

    private readonly listedIds: readonly string[] = $derived.by(() =>
        this.isLocked ? [] : (this.presentation.badge?.listedIds ?? []),
    );

    /** Whether new files pile up over the button, in place of its icon. */
    public readonly hasPile = $derived(this.stackedIds.length > 0);

    /** Whether the button has downloads to list when the pointer rests on it. */
    public readonly listsDownloads = $derived(this.listedIds.length > 0);

    /** The piled files, newest first. */
    public readonly stacked: readonly DownloadRowPresentation[] = $derived(this.rowsFor(this.stackedIds));

    /** Whether the list hangs under the button, in the top half of what the corner lies over, rather than above it. */
    public readonly opensDown: boolean = $derived.by(() => {
        const frame = this.frame;
        return frame !== null && frame.y + frame.height / 2 < this.room / 2;
    });

    /** The rows of the list from the top, the newest file nearest the button. */
    public readonly rows: readonly DownloadRowPresentation[] = $derived.by(() => {
        const newestFirst = this.rowsFor(this.listedIds);
        return this.opensDown ? newestFirst : newestFirst.reverse();
    });

    /** What the rows' words are laid out by, in the shown Space. */
    public readonly rowMenus: DownloadRowMenus | null = $derived.by(() => {
        const space = this.presentation.space;
        return space && new DownloadRowMenus(this.session, space, this.menus);
    });

    /** The window's downloads, which draw the files' pictures. */
    public get downloads(): Downloads | null {
        return this.source.downloads;
    }

    /** The pile's top file, which the button opens. */
    public get top(): DownloadState | null {
        return this.download(this.stackedIds[0]);
    }

    /** Whether the top file rises to the pointer resting on the button, until it is pressed. */
    private get isRaised(): boolean {
        const top = this.stackedIds[0];
        return top !== undefined && this.flyout.isOnButton && this.flyout.pressedId !== top;
    }

    /** Where each piled file's row keeps its picture, while the list shows. */
    private get places(): ReadonlyMap<string, DOMRectReadOnly> {
        return this.flyout.isShown ? this.measuredPlaces : new Map();
    }

    /** The button's frame in the layer, where the pile and the badge lie, or null before it is placed. */
    public get corner(): DOMRectReadOnly | null {
        return this.frame;
    }

    /** How far down from the layer's top a list that hangs under the button starts, or null for one above it. */
    public get listTop(): number | null {
        const frame = this.frame;
        if (!frame || !this.opensDown) return null;
        const { gap, inset, margin } = LibraryCornerState;
        return this.hasPile
            ? Math.max(frame.y + frame.height / 2 - this.nearRowHeight / 2 - inset, margin)
            : frame.y + frame.height + gap;
    }

    /** Where a list over the window starts across it, about its button, or null for one as wide as the sidebar. */
    public get listLeft(): number | null {
        const frame = this.frame;
        if (!frame || !this.spansWindow) return null;
        const { margin, listWidth } = LibraryCornerState;
        const start = frame.x + frame.width / 2 - listWidth / 2;
        return Math.max(margin, Math.min(start, this.roomAcross - listWidth - margin));
    }

    /** How wide the list is over the window, or null for one as wide as the sidebar. */
    public get listWidth(): number | null {
        return this.spansWindow ? LibraryCornerState.listWidth : null;
    }

    /** How far up from the layer's bottom a list above the button ends, or null for one under it. */
    public get listBottom(): number | null {
        const frame = this.frame;
        if (this.opensDown) return null;
        if (!frame) return 0;
        const { gap, inset, margin } = LibraryCornerState;
        const bottom = this.hasPile
            ? Math.min(frame.y + frame.height / 2 + this.nearRowHeight / 2 + inset, this.room - margin)
            : frame.y - gap;
        return Math.max(0, this.room - bottom);
    }

    /** The motion the piled files follow for what last moved them: the list, the pile, a press or the pointer. */
    public readonly pileTransition = $derived.by(() => {
        const now: PileMoment = {
            risen: this.places.size > 0,
            files: this.stackedIds.join(),
            pressed: this.flyout.pressedId,
            raised: this.isRaised,
        };
        const before = this.moment ?? now;
        this.moment = now;
        // The list's rising wins over a change of files, a press, or the pointer.
        const moves: readonly (readonly [boolean, Timing])[] = [
            [now.risen !== before.risen, tokens.utilityFanReveal],
            [now.files !== before.files, tokens.collection],
            [now.pressed !== before.pressed, tokens.press],
            [now.raised !== before.raised, tokens.hover],
        ];
        const timing = moves.find(([moved]) => moved)?.[1] ?? tokens.utilityFanReveal;
        return Timed.of(timing).transition("transform");
    });

    /** Whether the list covers the badge where it lies over the button, which tucks it away under the files. */
    public get badgeCovered(): boolean {
        return this.flyout.isShown && this.hasPile;
    }

    /** The badge's fade: away at once as the list covers it, back once the files have settled onto the pile. */
    public get badgeTransition(): string {
        return Timed.transitionStyle("opacity", this.badgeCovered ? tokens.dismissal : LibraryCornerState.badgeReturn);
    }

    /** Whether the badge shows: while there are new downloads to count, or downloads running. */
    public get showsBadge(): boolean {
        return this.badgeCount > 0 || this.badgeTransferring;
    }

    /**
     * How many new downloads the badge counts, as the Mac's
     * `BrowserSidebarLibraryCorner.unpiledCount(of:)`: every one the pile does
     * not show, a file gone from disk among them, as the pile is itself the
     * sign of the files in it, or all of them with no pile.
     */
    public get badgeCount(): number {
        const badge = this.badge;
        if (!badge) return 0;
        const piled = this.stackedIds.length;
        if (piled === 0) return badge.displayedCount;
        return Math.min(LibraryCornerState.maximumBadgeCount, Math.max(0, badge.newCount - piled));
    }

    /** The running downloads' finished fraction, which rings the badge, or null while it cannot be known. */
    public get badgeProgress(): number | null {
        return this.badge?.progress ?? null;
    }

    /** Whether downloads are running, which rings the badge, and shows its arrow where it has nothing to count. */
    public get badgeTransferring(): boolean {
        return this.badge?.isTransferring ?? false;
    }

    /** The badge's colours: the Space's, or the danger tint. */
    public get badgeAppearance(): BadgeAppearance {
        const presentation = this.presentation;
        return new BadgeAppearance(
            this.badge?.usesDangerTint ?? false,
            presentation.badgeColor,
            presentation.badgeTone,
        );
    }

    private get badge(): DownloadBadgeState | null {
        return this.presentation.badge;
    }

    // #endregion

    // #region Constructors

    public constructor(
        session: Session,
        presentation: UtilityPresentation,
        menus: CoreMenuPresenter,
        source: LibraryCornerSource,
    ) {
        this.session = session;
        this.presentation = presentation;
        this.menus = menus;
        this.source = source;
        const unseen = (): readonly string[] => this.unseenIds;
        const flyout = this.flyout;
        this.filesOnDisk = new DownloadFilesOnDisk({
            get downloads() {
                return source.downloads;
            },
            get ids() {
                return unseen();
            },
            get isAttended() {
                return flyout.isOnButton;
            },
        });
    }

    // #endregion

    // #region Actions - Files

    /** Opens the pile's top file, as a click on the button does. */
    public openTop(): void {
        const top = this.stackedIds[0];
        if (top !== undefined) this.openFile(top);
    }

    /** Opens the file in the app the system gives it, marks it seen, and hides the list. */
    public openFile(downloadId: string): void {
        this.flyout.dismiss();
        const download = this.download(downloadId);
        if (!download) return;
        this.rowMenus?.take(download, DownloadDestination.open);
        this.acknowledge(downloadId);
    }

    /** Marks the file seen, as it was opened or handed on. */
    public acknowledge(downloadId: string): void {
        void this.session.core.send(AcknowledgeDownload({ downloadId })).catch(() => undefined);
    }

    /** Opens the Library, which clears the pile, as the person has seen the files there. */
    public openLibrary(): void {
        this.flyout.dismiss();
        this.presentation.present(UtilitySurface.library);
    }

    /**
     * What the hand does with the file `downloadId` in the corner, as the
     * Mac's `BrowserSidebarLibraryCorner.hand(for:presentation:)`: a press
     * holds the list back, a file lifted leaves its place empty, and a file
     * handed on is marked seen and hides the list.
     */
    public hand(downloadId: string): DownloadHand {
        const flyout = this.flyout;
        return {
            press: (isDown) => flyout.press(downloadId, isDown),
            lift: () => flyout.lift(downloadId),
            put: (isHandedOn) => {
                if (isHandedOn) this.acknowledge(downloadId);
                flyout.put(downloadId, isHandedOn);
            },
        };
    }

    /** The file `downloadId`'s picture where it lies: on the pile, or in its row of the list. */
    public picture(downloadId: string): HTMLElement | null {
        const picture = this.pictureElements.get(downloadId);
        return picture?.isConnected ? picture : null;
    }

    /** Keeps where the file `downloadId`'s picture lies, so the hand can lift it from there. */
    public attachPicture(downloadId: string, picture: HTMLElement): () => void {
        this.pictureElements.set(downloadId, picture);
        return () => {
            if (this.pictureElements.get(downloadId) === picture) this.pictureElements.delete(downloadId);
        };
    }

    /** Whether `row`'s file lies on the pile, which draws its picture over its row. */
    public isPiled(row: DownloadRowPresentation): boolean {
        return this.stackedIds.includes(row.download.id);
    }

    private download(downloadId: string | undefined): DownloadState | null {
        if (downloadId === undefined) return null;
        return this.session.state.downloadRows.get(downloadId)?.download ?? null;
    }

    private rowsFor(ids: readonly string[]): DownloadRowPresentation[] {
        const rows = this.session.state.downloadRows;
        return ids.flatMap((id) => rows.get(id) ?? []);
    }

    // #endregion

    // #region Actions - Lying

    /** Where the piled file `downloadId` at `index` lies: in its row while the list shows, or on the pile. */
    public pileTransform(downloadId: string, index: number): string | undefined {
        const frame = this.frame;
        if (!frame) return undefined;
        const half = (DownloadThumbnailStyle.pile.frame ?? LibraryCornerState.pileSize) / 2;
        const place = this.places.get(downloadId);
        if (place) {
            const x = place.x + place.width / 2 - half;
            const y = place.y + place.height / 2 - half;
            return `translate(${x}px, ${y}px)`;
        }
        const lie =
            index === 0 ? null : LibraryCornerState.underneath[(index - 1) % LibraryCornerState.underneath.length];
        const piled = LibraryCornerState.pileSize / (half * 2);
        const scale = index === 0 && this.isRaised ? piled * LibraryCornerState.raisedScale : piled;
        const x = frame.x + frame.width / 2 + (lie?.x ?? 0) - half;
        const y = frame.y + frame.height / 2 + (lie?.y ?? 0) - half;
        return `translate(${x}px, ${y}px) rotate(${lie?.angle ?? 0}deg) scale(${scale})`;
    }

    // #endregion

    // #region Actions - Measuring

    /** Lays the corner over `layer`, the sidebar it covers, measuring where the button lies in it as either moves. */
    public attachLayer(layer: HTMLElement): () => void {
        this.layer = layer;
        this.spansWindow = layer.closest(".sidebar") === null;
        $effect(() => {
            const button = this.presentation.triggerButton;
            const observer = new ResizeObserver(() => this.measure());
            observer.observe(layer);
            if (button) observer.observe(button);
            const measure = (): void => this.measure();
            addEventListener("resize", measure);
            // Measuring reads the frame it writes, which the effect leaves to the observer.
            untrack(measure);
            return () => {
                observer.disconnect();
                removeEventListener("resize", measure);
            };
        });
        return () => {
            if (this.layer === layer) this.layer = null;
        };
    }

    /** Keeps the list, whose last row's middle stands on the button's while there is a pile. */
    public attachList(list: HTMLElement): () => void {
        this.list = list;
        this.remeasure();
        return () => {
            if (this.list === list) this.list = null;
        };
    }

    /** Keeps where the row of `downloadId` keeps its picture, so a piled file can land there. */
    public attachPlace(downloadId: string, place: HTMLElement): () => void {
        this.placeElements.set(downloadId, place);
        this.remeasure();
        return () => {
            if (this.placeElements.get(downloadId) === place) this.placeElements.delete(downloadId);
        };
    }

    /** Measures the corner once the list has taken its place, and again once it stands where its last row puts it. */
    private remeasure(): void {
        if (this.measuring) return;
        this.measuring = true;
        void tick().then(async () => {
            this.measure();
            await tick();
            this.measuring = false;
            this.measure();
        });
    }

    private measure(): void {
        const layer = this.layer;
        const button = this.presentation.triggerButton;
        if (!layer || !button?.isConnected) {
            this.frame = null;
            return;
        }
        const origin = layer.getBoundingClientRect();
        const box = button.getBoundingClientRect();
        // The button's own size about its middle, which a press scales.
        const width = button.offsetWidth;
        const height = button.offsetHeight;
        const middleX = box.left + box.width / 2 - origin.left;
        const middleY = box.top + box.height / 2 - origin.top;
        const frame = this.frame;
        const x = middleX - width / 2;
        const y = middleY - height / 2;
        if (!frame || frame.x !== x || frame.y !== y || frame.width !== width || frame.height !== height)
            this.frame = new DOMRectReadOnly(x, y, width, height);
        this.room = origin.height;
        this.roomAcross = origin.width;
        const rows = this.list?.querySelectorAll<HTMLElement>("[data-library-flyout-row]");
        this.nearRowHeight = rows?.[this.opensDown ? 0 : rows.length - 1]?.offsetHeight ?? 0;
        const places = new Map<string, DOMRectReadOnly>();
        for (const [id, place] of this.placeElements) {
            if (!place.isConnected) continue;
            const rect = place.getBoundingClientRect();
            places.set(
                id,
                new DOMRectReadOnly(rect.left - origin.left, rect.top - origin.top, rect.width, rect.height),
            );
        }
        this.measuredPlaces = places;
    }

    // #endregion
}
