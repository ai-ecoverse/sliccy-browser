import { innerHeight, innerWidth } from "svelte/reactivity/window";

import { DesignLayout, DesignSpacing, type DeviceLayout, type SpaceState } from "@crest/contracts";

import type { Session } from "../../Session";
import type { WindowChromeLayout } from "../WindowChromeLayout.svelte";
import { WindowFrameState } from "../WindowFrameState";
import type { WindowLayoutSource } from "./WindowLayout.svelte";

// #region Types

interface WindowSpaces {
    readonly spaces: readonly SpaceState[];
}

// #endregion

/** What this window's layout is placed by now, as the Mac's `BrowserRootModel.windowFacts`. */
export class WindowLayoutFacts implements WindowLayoutSource {
    // #region Variables

    private readonly session: Session;
    private readonly projection: WindowSpaces;
    private readonly chrome: WindowChromeLayout;

    public get layout(): DeviceLayout | null {
        return this.session.state.deviceLayout;
    }

    public get width(): number {
        return innerWidth.current ?? 0;
    }

    public get height(): number {
        return innerHeight.current ?? 0;
    }

    public get sidebarWidth(): number {
        return this.chrome.sidebarWidth;
    }

    public get sidebarShown(): boolean {
        return !this.chrome.sidebar.isCollapsed;
    }

    public get sidebarDocked(): boolean {
        return this.chrome.sidebarReserved;
    }

    public get pageOnly(): boolean {
        return this.chrome.showsPageOnly;
    }

    public get isFullScreen(): boolean {
        const { shell } = this.session;
        return shell !== null && WindowFrameState.frameOf(shell).fullscreen;
    }

    public get widgetsHeight(): number {
        const look = this.session.appearance.current.widgetLook ?? this.session.platform.standardWidgetLook;
        return look.points;
    }

    public get tabRowPitch(): number {
        const { tabSize, sidebarSpacing } = this.session.appearance.current;
        const row = Math.max(DesignLayout.sidebarPointerTarget, DesignLayout.sidebarRowHeight.points * tabSize);
        return row + DesignSpacing.extraExtraSmall.points * sidebarSpacing.factor;
    }

    public get spaceCount(): number {
        return this.projection.spaces.length;
    }

    // #endregion

    // #region Constructors

    public constructor(session: Session, projection: WindowSpaces, chrome: WindowChromeLayout) {
        this.session = session;
        this.projection = projection;
        this.chrome = chrome;
    }

    // #endregion
}
