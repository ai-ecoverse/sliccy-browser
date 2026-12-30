import { DesignBrandPalette } from "@crest/contracts";
import { DesignColor } from "@crest/design";

/** One paper layer of the Crest mark, back to front. */
export interface CrestMarkLayer {
    readonly id: string;
    readonly fill: string;
    readonly drop: number;
    readonly shadowOffset: number;
    readonly shadowRadius: number;
    readonly shadowOpacity: number;
    readonly keyline: boolean;
}

/**
 * Geometry, colors, and flat-vs-shadowed rendering parameters for Crest's mark
 * (`CrestStartPageMark` and `CrestMarkBannerShape` on its 64-point grid).
 */
export class CrestMarkDrawing {
    // #region Static Variables

    /** `CrestStartPageMarkMetrics`, on the mark's 64-point grid. */
    public static readonly metrics = {
        grid: 64,
        cornerRadius: 15,
        borderOpacity: 0.12,
        /** The side at and below which the mark is drawn flat, keylined rather than shadowed. */
        flatSide: 32,
        /** The keyline's width; drawn under the fill, only its outer half shows. */
        keylineWidth: 2.6,
        /** The near-black the paper layers' shadows fall in. */
        shadow: DesignColor.css(DesignBrandPalette.markShadow.color),
    } as const;

    /** `CrestMarkBannerShape`: a rounded rectangle cut at its foot into a soft swallowtail. */
    public static readonly bannerPath =
        "M17 13.8Q17 11 19.8 11L44.2 11Q47 11 47 13.8L47 32.2Q47 35 44.78 33.3L34.22 25.2" +
        "Q32 23.5 29.78 25.2L19.22 33.3Q17 35 17 32.2Z";

    /** The SVG viewBox for the 64-point grid. */
    public static readonly viewBox = `0 0 ${CrestMarkDrawing.metrics.grid} ${CrestMarkDrawing.metrics.grid}`;

    /** The ink tile background and keyline stroke color. */
    public static readonly inkFill = DesignColor.css(DesignBrandPalette.ink.color);

    /** The three paper layers back to front: sky, coral, butter. */
    public static readonly layers: readonly CrestMarkLayer[] = [
        {
            id: "sky",
            fill: DesignColor.css(DesignBrandPalette.sky.color),
            drop: 18,
            shadowOffset: 1.6,
            shadowRadius: 3.2,
            shadowOpacity: 0.3,
            keyline: false,
        },
        {
            id: "coral",
            fill: DesignColor.css(DesignBrandPalette.coral.color),
            drop: 9,
            shadowOffset: 2.2,
            shadowRadius: 2.6,
            shadowOpacity: 0.42,
            keyline: true,
        },
        {
            id: "butter",
            fill: DesignColor.css(DesignBrandPalette.butter.color),
            drop: 0,
            shadowOffset: 2.2,
            shadowRadius: 2.6,
            shadowOpacity: 0.42,
            keyline: true,
        },
    ];

    // #endregion

    // #region Variables

    private readonly id: string;
    private readonly readSize: () => number;

    /** Whether the mark renders flat with keylines rather than drop shadows. */
    public get isFlat(): boolean {
        return this.readSize() <= CrestMarkDrawing.metrics.flatSide;
    }

    /** The 1-device-pixel rim width expressed in grid units. */
    public get rim(): number {
        return (1 / (globalThis.devicePixelRatio || 1)) * (CrestMarkDrawing.metrics.grid / this.readSize());
    }

    /** The rim rectangle's inner width and height. */
    public get rimSize(): number {
        return CrestMarkDrawing.metrics.grid - this.rim;
    }

    /** The rim rectangle's corner radius. */
    public get rimRadius(): number {
        return CrestMarkDrawing.metrics.cornerRadius - this.rim / 2;
    }

    // #endregion

    // #region Constructors

    /** Creates a mark drawing scoped to a unique SVG filter prefix `id`. */
    public constructor(id: string, readSize: () => number) {
        this.id = id;
        this.readSize = readSize;
    }

    // #endregion

    // #region Actions - Drawing

    /** The SVG filter id for `layer`. */
    public filterId(layer: CrestMarkLayer): string {
        return `${this.id}-${layer.id}`;
    }

    /** The SVG filter reference for `layer`, or undefined when drawn flat. */
    public filterUrl(layer: CrestMarkLayer): string | undefined {
        return this.isFlat ? undefined : `url(#${this.filterId(layer)})`;
    }

    // #endregion
}
