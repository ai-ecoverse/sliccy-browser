import { DesignLayout, DesignSpacing, type DeviceAppearance, LayoutForm, type LayoutPieceKind } from "@crest/contracts";

import { LayoutEditorMetrics } from "./LayoutEditorMetrics";

/**
 * The corners of the plate under a piece, as the Mac's canvas rounds them:
 * the person's own where what it draws reaches the plate's edge in them, so
 * neither shows past the other, and the editor's under anything else.
 */
export class LayoutPlateCorners {
    // #region Static Variables

    /** The editor's own corners. */
    private static readonly standard = 10;

    /** The roundest a tab's chip in a bar gets: half its height. */
    private static readonly chipCapsule = 15;

    /** How far past the corner's curve a grabber's legs reach. */
    private static readonly leg = 8;

    // #endregion

    // #region Variables

    public readonly radius: number;

    /** The grabber at the ring's bottom right corner, which follows its curve. */
    public get grabber(): string {
        const { leg } = LayoutPlateCorners;
        const { plateInset, ringGap } = LayoutEditorMetrics;
        const curve = this.radius + ringGap + plateInset;
        return `M20 ${20 - curve - leg}v${leg}a${curve} ${curve} 0 0 1 ${-curve} ${curve}h${-leg}`;
    }

    // #endregion

    // #region Constructors

    /** The corners of a piece of `kind` in `form`, as `appearance` rounds the sidebar's layers. */
    public constructor(kind: LayoutPieceKind, form: LayoutForm, appearance: DeviceAppearance) {
        this.radius = LayoutPlateCorners.radius(kind, form, appearance);
    }

    // #endregion

    // #region Actions - Measuring

    private static radius(kind: LayoutPieceKind, form: LayoutForm, appearance: DeviceAppearance): number {
        const { role } = kind;
        const isColumn = form === LayoutForm.column;
        const drawsTabs = role.standsAsPins || role.countsTabRows;
        const drawsField = isColumn
            ? role.standsAsFieldInColumn || role.standsAsCard
            : form.isAcross && role.standsAsField && !role.standsAsCard;
        if (!drawsTabs && !drawsField) return LayoutPlateCorners.standard;
        const outer =
            drawsTabs && !isColumn
                ? Math.min(appearance.cornerRadius, LayoutPlateCorners.chipCapsule)
                : LayoutPlateCorners.layer(appearance);
        return Math.max(0, outer - LayoutEditorMetrics.plateInset);
    }

    /** The corners of a layer of the sidebar, as `--sidebar-layer-radius`. */
    private static layer({ cornerRadius, tabSize }: DeviceAppearance): number {
        const { sidebarMinimumRowHeight, sidebarRowHeight } = DesignLayout;
        const row = Math.max(sidebarMinimumRowHeight, sidebarRowHeight.points * tabSize);
        return Math.min(cornerRadius + Math.min(cornerRadius, DesignSpacing.extraSmall.points), row / 2);
    }

    // #endregion
}
