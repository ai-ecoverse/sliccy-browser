import { MediaQuery } from "svelte/reactivity";

import {
    type BannerOpacity,
    BannerSetting,
    SpaceBannerPattern,
    type SpaceBranding,
    type SpacePaint,
} from "@crest/contracts";

import { BannerField } from "./BannerField";

/**
 * What `BannerLayers` draws on this device: the opacities the core gives a
 * paint for the device's accessibility settings, the grain's strength, which
 * is this platform's own, and the SVG field.
 */
export class BannerAppearance {
    // #region Static Variables

    /** Reduced-transparency grain opacity on Windows (where grain stays one canvas layer). */
    private static readonly reducedTransparencyGrainOpacity = 0.24;

    // #endregion

    // #region Variables

    private readonly reducedTransparency: MediaQuery;
    private readonly moreContrast: MediaQuery;
    private readonly gradientId: string;

    /** The device's transparency and contrast settings, as the core names the two together. */
    private readonly setting = $derived.by(
        () =>
            BannerSetting.all.find(
                (setting) =>
                    setting.reducesTransparency === this.reducedTransparency.current &&
                    setting.increasesContrast === this.moreContrast.current,
            ) ?? BannerSetting.standard,
    );

    // #endregion

    // #region Constructors

    public constructor(uid: string) {
        this.reducedTransparency = new MediaQuery("(prefers-reduced-transparency: reduce)");
        this.moreContrast = new MediaQuery("(prefers-contrast: more)");
        this.gradientId = `space-banner-${uid.replace(/:/g, "")}`;
    }

    // #endregion

    // #region Actions - Layers

    /** How strongly `paint`'s banner draws its colors and its veil, as the core works out for this device's settings. */
    public opacity(paint: SpacePaint): BannerOpacity {
        return paint.banner.find((opacity) => opacity.setting === this.setting) ?? paint.banner[0];
    }

    /** The grain overlay opacity for `branding`. */
    public grainOpacity(branding: SpaceBranding): number {
        const factor = this.reducedTransparency.current
            ? BannerAppearance.reducedTransparencyGrainOpacity
            : SpaceBannerPattern.fullGrainOpacity;
        return branding.textureStrength * factor;
    }

    /** The SVG field shapes and gradient definitions for `branding` and `paint` at `width` by `height`. */
    public field(branding: SpaceBranding, paint: SpacePaint, width: number, height: number): BannerField {
        return new BannerField(branding, paint, this.gradientId, width, height);
    }

    // #endregion
}
