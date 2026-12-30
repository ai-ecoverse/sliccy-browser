import { LayoutEdge } from "@crest/contracts";

import type { WindowPalette } from "../../palette/WindowPalette.svelte";
import type { Session } from "../../Session";
import type { MenuLayer } from "../ContextMenu/MenuLayer.svelte";
import { PointerHold } from "../PointerHold";
import { WindowPrompts } from "../prompts/WindowPrompts.svelte";
import type { WindowAppMenu } from "../WindowAppMenu.svelte";
import type { WindowSpaceState } from "../WindowSpaceState.svelte";
import { EdgeReveal } from "./EdgeReveal.svelte";
import type { LayoutEditorState } from "./Editor/LayoutEditorState.svelte";
import { LayoutItems } from "./LayoutItems";
import type { WindowLayout } from "./WindowLayout.svelte";

// #region Types

/** The parts of the window that hold its bars out. */
interface WindowEdgesSource {
    readonly session: Session;
    readonly layout: WindowLayout;
    readonly projection: WindowSpaceState;
    readonly palette: WindowPalette;
    readonly appMenu: WindowAppMenu;
    readonly menuLayer: MenuLayer;
    readonly layoutEditor: LayoutEditorState;
}

// #endregion

/** The bars along a window's top and bottom, and the side across from its sidebar, as they hide and come out. */
export class WindowEdges {
    // #region Variables

    private readonly source: WindowEdgesSource;

    /** The strip along the window's top, with its minimize, maximize and close buttons. */
    public readonly top: EdgeReveal;

    /** The bar along the window's bottom. */
    public readonly bottom: EdgeReveal;

    /** The sides by where they stand, one of which is across the window from the sidebar. */
    private readonly sides: ReadonlyMap<LayoutEdge, EdgeReveal>;

    /** The side across the window from the sidebar, or null where the layout has none. */
    public get far(): EdgeReveal | null {
        const { farSide } = this.source.layout;
        return farSide && (this.sides.get(farSide.edge) ?? null);
    }

    /**
     * How much of the window's top a hiding strip takes while it is out. Unlike the Mac's, which slides in over
     * the page on a ground of its own, it grows the window's top border over the pages, and back as it goes.
     */
    public get topRoom(): number {
        return this.top.hides && !this.top.isConcealed ? this.source.layout.titleBarDepth : 0;
    }

    // #endregion

    // #region Constructors

    public constructor(source: WindowEdgesSource) {
        this.source = source;
        const { layout } = source;
        this.top = this.revealAt(LayoutEdge.top, () => layout.titleBarHides);
        this.bottom = this.revealAt(LayoutEdge.bottom, () => layout.bottom?.hides ?? false);
        this.sides = new Map(
            [LayoutEdge.leading, LayoutEdge.trailing].map((edge) => [
                edge,
                this.revealAt(edge, () => layout.farSide?.edge === edge && layout.farSide.hides),
            ]),
        );
    }

    // #endregion

    // #region Actions - Revealing

    private revealAt(edge: LayoutEdge, hides: () => boolean): EdgeReveal {
        const { session, appMenu, menuLayer } = this.source;
        const isNeeded = (): boolean => this.isNeeded(edge);
        return new EdgeReveal({
            shell: session.shell,
            appearance: session.appearance,
            edge,
            get hides() {
                return hides();
            },
            get isNeeded() {
                return isNeeded();
            },
            get showsMenu() {
                return menuLayer.isOpen || appMenu.isOpen || PointerHold.pieceFlyout.isHeld;
            },
        });
    }

    /**
     * Whether something keeps the bar at `edge` out: the layout editor, over which the window's own buttons stay in
     * reach, or the address field there while the palette stands at it or the page's request waits under it.
     */
    private isNeeded(edge: LayoutEdge): boolean {
        const { session, layout, layoutEditor, projection, palette } = this.source;
        if (edge === LayoutEdge.top && layoutEditor.isPresented) return true;
        const route = layout.placement?.siteRoute;
        const holdsAddress = LayoutItems.pieces(layout.at(edge)?.rows ?? []).some((piece) => piece.id === route);
        if (!holdsAddress) return false;
        const pageId = projection.page?.id;
        const waits = pageId !== undefined && WindowPrompts.of(session)?.permissionOn(pageId);
        return palette.standsAtField || Boolean(waits);
    }

    // #endregion
}
