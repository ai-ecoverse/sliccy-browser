import type { BrandColor, DesignRgb } from "@crest/contracts";

/** How a color the core generates is written for CSS and for the values the core takes back. */
export class DesignColor {
    // #region Constructors

    private constructor() {}

    // #endregion

    // #region Actions - Formatting

    /** The channels alone, for CSS that adds its own alpha. */
    public static channels(color: DesignRgb): string {
        return `${color.red} ${color.green} ${color.blue}`;
    }

    /** `color` as an opaque CSS color. */
    public static css(color: DesignRgb): string {
        return `rgb(${DesignColor.channels(color)})`;
    }

    /** `color` as `#rrggbb`. */
    public static hex(color: DesignRgb): string {
        const channels = [color.red, color.green, color.blue];
        return `#${channels.map((value) => value.toString(16).padStart(2, "0")).join("")}`;
    }

    /** `color` as an opaque `BrandColor`, whose channels run from 0 to 1. */
    public static brandColor(color: DesignRgb): BrandColor {
        return { red: color.red / 255, green: color.green / 255, blue: color.blue / 255, alpha: 1 };
    }

    // #endregion
}
