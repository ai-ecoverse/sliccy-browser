import { LookNumber, type SpaceBranding } from "@crest/contracts";

// #region Types

/** The look's numbers as its record holds them, those a drag moves standing in for the core's until it has them. */
export type LookNumbers = Pick<
    SpaceBranding,
    "bannerStrength" | "readabilityFade" | "folderColorIntensity" | "textureStrength"
>;

// #endregion

/**
 * A slider under More Customization: the core's number it moves, which names
 * it and words its ends (`LookNumber`), and where a look holds that number,
 * so the thumb and its readout follow the pointer without waiting for the
 * core.
 */
export class LookSlider {
    // #region Static Variables

    public static readonly strength = new LookSlider(LookNumber.strength, "bannerStrength");
    public static readonly fade = new LookSlider(LookNumber.fade, "readabilityFade");
    public static readonly folderColors = new LookSlider(LookNumber.folderColors, "folderColorIntensity");
    public static readonly texture = new LookSlider(LookNumber.texture, "textureStrength");

    /** Every slider, in the order the core lists its numbers. */
    public static readonly all: readonly LookSlider[] = [
        LookSlider.strength,
        LookSlider.fade,
        LookSlider.folderColors,
        LookSlider.texture,
    ];

    // #endregion

    // #region Variables

    /** The core's number the slider moves. */
    public readonly number: LookNumber;
    private readonly field: keyof LookNumbers;

    // #endregion

    // #region Constructors

    private constructor(number: LookNumber, field: keyof LookNumbers) {
        this.number = number;
        this.field = field;
    }

    // #endregion

    // #region Actions - Looks

    /** The number as `look` holds it. */
    public value(look: LookNumbers): number {
        return look[this.field];
    }

    /** `numbers` with this one at `value`. */
    public holding(numbers: Partial<LookNumbers> | null, value: number): Partial<LookNumbers> {
        return { ...numbers, [this.field]: value };
    }

    /** What the slider reads at `value`: the core's word for an end that has one, else a percentage. */
    public readout(value: number): string {
        const { noneTitle, fullTitle } = this.number;
        if (value <= 0 && noneTitle) return noneTitle;
        if (value >= 1 && fullTitle) return fullTitle;
        return `${Math.round(value * 100)}%`;
    }

    // #endregion
}
