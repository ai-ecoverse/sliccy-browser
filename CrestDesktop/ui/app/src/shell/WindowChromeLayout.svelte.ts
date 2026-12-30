import { tick, untrack } from "svelte";

import {
    AppearanceNumber,
    PeekLabel,
    SettingsSection,
    SidebarChromeLabel,
    type SpaceState,
    type TabState,
    TextFormat,
    WindowChromeLabel,
} from "@crest/contracts";
import { motion as tokens, type SpringCurve, SpringMotion } from "@crest/design";

import { Timed } from "../animation/Timed";
import { BrandColorStyle } from "../appearance/BrandColorStyle";
import type { Session } from "../Session";
import { ChromeLook } from "../spaces/ChromeLook.svelte";
import { SpacePager } from "../spaces/SpacePager";
import { SpacePagerHeading } from "../spaces/SpacePagerHeading.svelte";
import { CardSnapHold } from "./CardSnapHold";
import { PageFullscreen } from "./PageFullscreen";
import type { WindowSidebar } from "./Sidebar/WindowSidebar.svelte";
import { SidebarLayoutStore } from "./SidebarLayoutStore";
import { SidebarPresentation } from "./SidebarPresentation";
import { SidebarTreatments } from "./SidebarTreatments";
import { WindowFrameState } from "./WindowFrameState";
import { WindowMaterial } from "./WindowMaterial.svelte";

// #region Types

/** The window and Spaces whose chrome is drawn. */
interface ChromeLayoutSource {
    readonly session: Session;
    readonly space: SpaceState | undefined;
    readonly spaces: readonly SpaceState[];
}

// #endregion

/** The desktop window's page and sidebar geometry, as the Mac's BrowserWindowState keeps it. */
export class WindowChromeLayout {
    // #region Static Variables

    /** Formats the split card's accessibility label. */
    private static readonly text = TextFormat.shared;

    // #endregion

    // #region Variables

    /** The window and its Spaces. */
    private readonly source: ChromeLayoutSource;

    /** The width last saved to this device. */
    private committedWidth: number;

    /** Whether the sidebar was docked when its presentation was last saved. */
    private presentedBefore: boolean;

    /** The Space the window's pager is on its way to, whose look the window's chrome takes as a slide sets off. */
    private readonly heading = SpacePagerHeading.shared;

    /** The sidebar's morph between the dock, floating card and reveal edge. */
    public readonly sidebarMorph: WindowSidebar["morph"];

    /**
     * The sidebar reveal edge's portal target: a layer after the page area,
     * since Chromium lays each box's drag area over those before it.
     */
    public edgeHost = $state<HTMLDivElement | null>(null);

    /** The element that takes the Space's chrome look. */
    public windowRoot = $state<HTMLDivElement | null>(null);

    /** The fullscreen page and its native disclosure. */
    public readonly fullscreen: PageFullscreen;

    /** The selected material and its native window backdrop. */
    public readonly material: WindowMaterial;

    private sidebarPlacement: SidebarPresentation;
    private hasSidebarReservation: boolean;
    /** Where the sidebar stands while it is tucked away: off its edge, or out over the page. */
    private tuckedSidebar = $state(SidebarPresentation.collapsed);

    private isPageOnly = $state(false);

    /** Whether the sidebar was docked when the window began showing its page only, so it docks again when it ends. */
    private pageOnlyDocksSidebar = false;

    /**
     * Whether the window shows its page only: the sidebar and every side and
     * bar of the layout hide until the pointer reaches them.
     */
    public get showsPageOnly(): boolean {
        return this.isPageOnly;
    }

    /** Whether the layout hides the sidebar until the pointer reaches its edge, as this window last followed it. */
    private layoutHidesSidebar: boolean;

    /** Whether the sidebar only comes out over the page, which has the full screen. */
    private get tucksSidebar(): boolean {
        return this.fullscreen.active;
    }

    /** Whether the sidebar is docked or on its way there, or would be were it not tucked away. */
    private get docksSidebar(): boolean {
        const { current } = this.sidebarMorph;
        return this.tucksSidebar || !current ? this.sidebarPlacement.isDocked : current.docks;
    }

    /** The sidebar floats over the page while it is tucked away, without changing its saved placement. */
    public get sidebar(): SidebarPresentation {
        return this.tucksSidebar ? this.tuckedSidebar : this.sidebarPlacement;
    }

    /** Whether the ordinary sidebar is available, including its fullscreen hover edge. */
    public get showsSidebar(): boolean {
        return !this.fullscreen.active || this.appearance.revealsSidebarInFullScreen;
    }

    /** Whether the page leaves room for the sidebar during the current phase. */
    public get sidebarReserved(): boolean {
        return !this.tucksSidebar && this.hasSidebarReservation;
    }

    /** The current sidebar width in pixels, including while resizing. */
    public sidebarWidth: number;

    /** The current device appearance preferences. */
    public readonly appearance: Session["appearance"]["current"];

    /** The appearance choices that dress the window's tabs, folders and address field. */
    public readonly treatments: SidebarTreatments;

    /** Whether the shell frame has no rounded corners. */
    public readonly cornerless: boolean;

    /** The gap between the page, the window border and the sidebar. */
    public readonly pageSeam: number;

    /** The page card's corner follows the window's. */
    public readonly pageCorner: number;

    /** The border and seam together, in pixels. */
    public get windowInset(): number {
        return this.appearance.windowBorderWidth + this.pageSeam;
    }

    /** The chosen accent, where the window's accent overrides its Space's color. */
    public get customAccent(): string | undefined {
        const accent = this.source.session.appearance.customAccent;
        return accent ? BrandColorStyle.css(accent) : undefined;
    }

    /** The selected-tab fill used with a device accent override. */
    public get customSelectedFill(): string | undefined {
        return this.source.session.appearance.customAccent
            ? "color-mix(in srgb, var(--chrome-accent) 18%, var(--surface-selected))"
            : undefined;
    }

    // #endregion

    // #region Constructors

    /** Follows the pager's look and restores the sidebar placement saved on this device. */
    public constructor(opened: Session, source: ChromeLayoutSource, windowSidebar: WindowSidebar) {
        this.source = source;
        this.material = new WindowMaterial(opened, source);
        this.fullscreen = new PageFullscreen(source.session.shell);
        this.appearance = $derived(this.source.session.appearance.current);
        this.treatments = new SidebarTreatments(opened.appearance);
        this.cornerless = $derived(WindowFrameState.isCornerless(this.source.session.shell));
        this.pageSeam = $derived(
            (this.appearance.windowBorderWidth * 1.5) / AppearanceNumber.windowBorderWidth.standard,
        );
        // BrowserChromeAppearance uses Crest's radius when the host has no window-corner measurement.
        this.pageCorner = $derived(this.appearance.isBorderless ? 0 : 13);
        this.sidebarMorph = windowSidebar.morph;
        const layout = this;
        new ChromeLook(
            SpacePager.shared,
            {
                get element() {
                    return layout.windowRoot;
                },
                get spaces() {
                    return (source.session.coreVersion, source.spaces);
                },
                get keepsAccent() {
                    return layout.customAccent !== undefined;
                },
            },
            opened.paints,
        );
        const restored = untrack(() => ({
            presented: SidebarLayoutStore.shared.initialIsPresented(source.session.windowId),
            width: SidebarLayoutStore.shared.initialWidth(source.session.windowId),
        }));
        // Until the core says which side is the sidebar's, one is hidden only where every side the layout opens is.
        const sides = untrack(() => source.session.state.deviceLayout?.regions ?? []).filter(
            (region) => region.edge.isSide && region.extent > 0,
        );
        this.layoutHidesSidebar = sides.length > 0 && sides.every((region) => region.autoHides);
        const docks = restored.presented && !this.layoutHidesSidebar;
        this.sidebarPlacement = $state(docks ? SidebarPresentation.docked : SidebarPresentation.collapsed);
        this.hasSidebarReservation = $state(docks);
        this.sidebarWidth = $state(restored.width);
        this.committedWidth = restored.width;
        this.presentedBefore = restored.presented;
        $effect(() => {
            const presented = this.sidebarPlacement.isDocked;
            untrack(() => this.commitSidebarPresentation(presented));
        });
        $effect(() => {
            if (!this.tucksSidebar) this.tuckedSidebar = SidebarPresentation.collapsed;
        });
    }

    // #endregion

    // #region Actions - Window chrome

    /**
     * Applies the foreground tone of the Space the chrome wears over `space`,
     * the one the core shows, and the current frame and sidebar placement.
     */
    public windowClass(space: SpaceState): string {
        const { paints } = this.source.session;
        return `browser-window main-chrome with-title-bar ${paints.toneOf(this.worn(space)).readsLight ? "reads-light" : "reads-dark"} sidebar-${this.sidebar.name}${this.cornerless ? " cornerless" : ""}`;
    }

    /** Takes the device's chosen accent, or, with no override, that of the Space the chrome wears over `space`. */
    public chromeAccent(space: SpaceState): string {
        return this.customAccent ?? BrandColorStyle.css(this.worn(space).settings.paint.primary);
    }

    /**
     * Takes the device's chosen accent, or, with no override, `space`'s own,
     * whatever Space the chrome wears: a Space manager card's rows take their
     * own Space's accent, as the Mac's cards do.
     */
    public spaceAccent(space: SpaceState): string {
        return this.customAccent ?? BrandColorStyle.css(space.settings.paint.primary);
    }

    /**
     * The Space the window's chrome wears over `space`, the one the core
     * shows, as the Mac's SpacePagerColorScheme: the one the Space pager is on
     * its way to, so the chrome turns as a slide sets off rather than once the
     * core shows the Space it landed on.
     */
    private worn(space: SpaceState): SpaceState {
        return this.heading.worn(space, this.source.spaces);
    }

    // #endregion

    // #region Actions - Sidebar placement

    /** Floats a docked sidebar, or docks a floating one. */
    public toggleDock(): void {
        this.sidebarMorph.current?.toggle();
    }

    /**
     * Shows the page only, hiding the sidebar and every side and bar until
     * the pointer reaches it, or brings them back as they were, as the Mac's
     * `BrowserChromeState.togglePageOnly` does.
     */
    public togglePageOnly(): void {
        if (this.isPageOnly) {
            this.isPageOnly = false;
            if (this.pageOnlyDocksSidebar) this.dockSidebar(true);
            this.pageOnlyDocksSidebar = false;
            return;
        }
        this.pageOnlyDocksSidebar = this.docksSidebar;
        this.isPageOnly = true;
        this.dockSidebar(false);
    }

    /**
     * Follows whether the layout hides the sidebar until the pointer reaches
     * it. One it hides keeps out of the way as a hidden sidebar does, and
     * docks again once the layout keeps it shown, as the Mac's shell has it.
     */
    public followSidebar(hides: boolean): void {
        if (hides === this.layoutHidesSidebar) return;
        this.layoutHidesSidebar = hides;
        this.dockSidebar(!hides);
    }

    /** Docks the sidebar or puts it away: with its motion, or at once while it is tucked away and nothing shows of it. */
    private dockSidebar(docks: boolean): void {
        if (docks === this.docksSidebar) return;
        if (this.tucksSidebar || !this.sidebarMorph.current) {
            this.sidebarPlacement = docks ? SidebarPresentation.docked : SidebarPresentation.collapsed;
            this.hasSidebarReservation = docks;
            return;
        }
        this.toggleDock();
    }

    /** Gives the sidebar the placement reached by its animation. */
    public showSidebar(next: SidebarPresentation): void {
        if (this.tucksSidebar) {
            this.tuckedSidebar = next.isDocked ? SidebarPresentation.floating : next;
            return;
        }
        this.sidebarPlacement = next;
    }

    /** Gives the page its final viewport at the sidebar's handoff. */
    public reserveSidebar(reserves: boolean): void {
        if (!this.tucksSidebar) this.hasSidebarReservation = reserves;
    }

    /** Updates the width while the resize handle moves. */
    public resizeSidebar(width: number): void {
        this.sidebarWidth = width;
    }

    /** Saves the width once the person releases the resize handle. */
    public commitSidebarWidth(width: number): void {
        if (width === this.committedWidth) return;
        this.committedWidth = width;
        SidebarLayoutStore.shared.capture(this.source.session.windowId, { width });
    }

    /** Keeps the docked state on this device once it changes. */
    private commitSidebarPresentation(presented: boolean): void {
        if (presented === this.presentedBefore) return;
        this.presentedBefore = presented;
        SidebarLayoutStore.shared.capture(this.source.session.windowId, { isPresented: presented });
    }

    // #endregion
}
