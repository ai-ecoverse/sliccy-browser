import {
    DesignLayout,
    DesignSpacing,
    type LayoutColumnFacts,
    type LayoutEditFacts,
    type LayoutEditorFacts as EditorFacts,
    LayoutPieceKind,
    type LayoutPinRows,
    type WindowFacts,
} from "@crest/contracts";

import type { Session } from "../../../Session";
import { SidebarLayout } from "../../SidebarLayout";
import type { WindowSpaceState } from "../../WindowSpaceState.svelte";
import type { WindowLayout } from "../WindowLayout.svelte";
import { LayoutEditorMetrics } from "./LayoutEditorMetrics";
import type { LayoutFaceContents } from "./LayoutFaceContents.svelte";

// #region Types

/** A piece whose edge follows the grabber a person drags, and how long it stands for now. */
export interface PieceStretch {
    readonly id: string;
    readonly length: number;
}

// #endregion

/** What the core needs of this window to stand and edit a layout in it, as the Mac's `BrowserLayoutEditorFacts`. */
export class LayoutEditorFacts {
    // #region Static Variables

    /** A button the address field holds stands this far in from the field's end. */
    private static readonly heldInset = 4;

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly layout: WindowLayout;
    private readonly projection: WindowSpaceState;
    private readonly contents: LayoutFaceContents;

    /** The window as the editor shows it: whatever it hides stands, and nothing floats. */
    public get window(): WindowFacts | null {
        const facts = this.layout.facts;
        return facts && { ...facts, sidebarShown: true, sidebarDocked: true, pageOnly: false };
    }

    /** What an edit of the layout needs. */
    public get edit(): LayoutEditFacts {
        return {
            columnGap: this.layout.facts?.columnGap ?? DesignSpacing.small.points,
            pinRows: this.pinRows,
            sidebarWidth: this.layout.facts?.sidebarWidth ?? null,
        };
    }

    /** What the core stands the editor's own parts by. */
    public get editor(): EditorFacts {
        const { pinSpacing } = this.session.appearance.current;
        return {
            blockGap: DesignSpacing.small.points,
            titleLine: null,
            mostPins: Math.max(0, ...this.projection.spaces.map((space) => this.contents.pinsOf(space).length)),
            pinnedPitch: this.tileHeight + pinSpacing,
            pinnedGap: pinSpacing,
            pinRows: this.pinRows,
            heldButton: this.layout.facts?.drawing.heldWidth ?? 0,
            heldInset: LayoutEditorFacts.heldInset,
            grip: LayoutEditorMetrics.grip,
        };
    }

    /** How many tabs the shown Space pins, whose room stands while a lock keeps them out of sight. */
    private get pinCount(): number {
        return this.contents.pinsOf(this.contents.space).length;
    }

    private get tileHeight(): number {
        const { tabSize } = this.session.appearance.current;
        return Math.max(DesignLayout.sidebarMinimumPinHeight, DesignLayout.sidebarPinHeight * tabSize);
    }

    private get pinRows(): LayoutPinRows {
        const { pinLayout, pinSpacing, tabSize } = this.session.appearance.current;
        return {
            requested: SidebarLayout.requestedPinColumns(tabSize, pinLayout.preferredColumns),
            minimumTileWidth: SidebarLayout.minimumPinWidth(tabSize),
            tileSpacing: pinSpacing,
            tileInset: 0,
        };
    }

    // #endregion

    // #region Constructors

    public constructor(
        session: Session,
        layout: WindowLayout,
        projection: WindowSpaceState,
        contents: LayoutFaceContents,
    ) {
        this.session = session;
        this.layout = layout;
        this.projection = projection;
        this.contents = contents;
    }

    // #endregion

    // #region Actions - Measuring

    /**
     * What the pieces down a side stand by, the pinned tabs in as many rows as
     * a piece that holds `pinRows` of them has, while the piece `stretch` names
     * follows its grabber.
     */
    public column(window: WindowFacts, pinRows: number, stretch: PieceStretch | null): LayoutColumnFacts {
        return {
            columnGap: window.columnGap,
            tabRowPitch: window.drawing.tabRowPitch,
            pinnedHeight: this.pinnedHeight(window, pinRows),
            tileInset: 0,
            widgetsHeight: window.drawing.widgetsHeight,
            pinCount: this.pinCount,
            extensionPins: this.contents.extensionCount,
            stretchId: stretch?.id ?? null,
            stretchLength: stretch?.length ?? 0,
            spaceCount: window.drawing.spaceCount,
        };
    }

    /** How tall the pinned tabs stand across the sidebar in `held` rows, or as many as the shown Space's need. */
    private pinnedHeight(window: WindowFacts, held: number): number {
        const { pinLayout, pinSpacing, tabSize } = this.session.appearance.current;
        const width = window.sidebarWidth - 2 * LayoutPieceKind.sideInsetPoints;
        const columns = SidebarLayout.pinCapacity(width, tabSize, pinSpacing, pinLayout.preferredColumns);
        const rows = Math.max(1, held, Math.ceil(this.pinCount / columns));
        return Math.max(LayoutPieceKind.unitPoints, rows * this.tileHeight + (rows - 1) * pinSpacing);
    }

    // #endregion
}
