import {
    AppearanceNumber,
    DesignBrandTheme,
    DesignElevation,
    DesignLayout,
    DesignMotion,
    DesignOpacity,
} from "@crest/contracts";

import { DesignTokens } from "./DesignTokens";
import { DesktopMaterial } from "./DesktopMaterial";
import { SpringMotion } from "./SpringMotion";

/** Formats Crest's design tokens as CSS custom properties for stylesheets. */
export class DesignStylesheet {
    // #region Static Variables

    public static readonly shared = new DesignStylesheet(DesignTokens.shared);

    // #endregion

    // #region Variables

    private readonly tokens: DesignTokens;

    // #endregion

    // #region Constructors

    /** Creates a stylesheet formatter reading from `tokens`. */
    public constructor(tokens: DesignTokens) {
        this.tokens = tokens;
    }

    // #endregion

    // #region Actions - Formatting

    /** Every token as a CSS custom property, for styles that do not read the values in script. */
    public variables(): Record<string, string> {
        const result: Record<string, string> = {};
        for (const [name, value] of Object.entries(this.tokens.radius)) {
            result[`--crest-radius-${name}`] = `${value}px`;
        }
        for (const [name, value] of Object.entries(this.tokens.spacing)) {
            result[`--crest-space-${name}`] = `${value}px`;
        }
        for (const [name, value] of Object.entries(this.tokens.brand)) {
            result[`--crest-${DesignStylesheet.kebab(name)}`] = `rgb(${value.join(" ")})`;
        }
        for (const [name, { light, dark }] of Object.entries({ ...this.tokens.brandTheme, ...this.tokens.status })) {
            result[`--crest-${DesignStylesheet.kebab(name)}-light`] = `${light.join(" ")}`;
            result[`--crest-${DesignStylesheet.kebab(name)}-dark`] = `${dark.join(" ")}`;
        }
        result["--crest-menu-row-height"] = `${DesignLayout.menuRowHeight.points}px`;
        result["--crest-font-system"] = this.tokens.typography.system;
        result["--crest-font-display"] = this.tokens.typography.display;
        result["--crest-font-display-weight"] = `${this.tokens.typography.displayWeight}`;
        for (const { role, family } of this.tokens.typography.roles) {
            const prefix = `--crest-type-${DesignStylesheet.kebab(role.name)}`;
            result[prefix] = `${role.weight} ${role.size}px/${role.lineHeight}px ${family}`;
            result[`${prefix}-size`] = `${role.size}px`;
            result[`${prefix}-tracking`] = `${role.tracking}px`;
            result[`${prefix}-digits`] = role.tabular ? "tabular-nums" : "normal";
        }
        this.surfaceVariables(result);
        for (const role of DesignLayout.all) {
            result[`--crest-layout-${DesignStylesheet.kebab(role.name)}`] = `${role.points}px`;
        }
        const progress = SpringMotion.easing(this.tokens.motion.loadingProgress);
        result["--crest-loading-progress"] = `${progress.duration}ms ${progress.easing}`;
        result["--crest-download-progress-revolution"] = `${DesignMotion.downloadProgressRevolutionMilliseconds}ms`;
        const collection = SpringMotion.easing(this.tokens.motion.collection);
        result["--crest-collection-motion"] = `${collection.duration}ms ${collection.easing}`;
        // A picker's selection moving with the page it shows, as the Space picker's moves with a Space's.
        const spaceSwipe = SpringMotion.easing(this.tokens.motion.spaceSwipe);
        result["--crest-space-swipe-motion"] = `${spaceSwipe.duration}ms ${spaceSwipe.easing}`;
        const { completionHold, completionSweep } = this.tokens.motion;
        const cycle = completionHold + completionSweep;
        result["--crest-completion-cycle"] = `${cycle}ms`;
        result["--crest-completion-hold"] = `linear(0 ${(completionHold / cycle) * 100}%, 1)`;
        // Rows making room for a lift, which the stylesheet runs as transitions.
        const dragSource = SpringMotion.easing(this.tokens.motion.dragSource);
        result["--crest-drag-source-duration"] = `${dragSource.duration}ms`;
        result["--crest-drag-source-easing"] = dragSource.easing;
        result["--crest-row-surface-duration"] = `${this.tokens.motion.surface.duration * 1000}ms`;
        result["--crest-row-surface-easing"] = DesignStylesheet.kebab(this.tokens.motion.surface.ease);
        const { controlState, sidebarScrollBubble } = this.tokens.motion;
        result["--crest-control-state-motion"] =
            `${controlState.duration * 1000}ms ${DesignStylesheet.kebab(controlState.ease)}`;
        result["--crest-sidebar-scroll-bubble-motion"] =
            `${sidebarScrollBubble.duration * 1000}ms ${DesignStylesheet.kebab(sidebarScrollBubble.ease)}`;
        result["--crest-sidebar-scroll-bubble-hidden-scale"] = String(DesignMotion.sidebarScrollBubbleHiddenScale);
        result["--crest-sidebar-row-height"] = `${this.tokens.layout.sidebarRowHeight}px`;
        result["--crest-sidebar-row-minimum"] = `${DesignLayout.sidebarMinimumRowHeight}px`;
        result["--crest-sidebar-pin-height"] = `${DesignLayout.sidebarPinHeight}px`;
        result["--crest-sidebar-pin-minimum"] = `${DesignLayout.sidebarMinimumPinHeight}px`;
        result["--crest-sidebar-pointer-target"] = `${DesignLayout.sidebarPointerTarget}px`;
        result["--crest-sidebar-favicon-size"] = `${DesignLayout.sidebarFaviconSize}px`;
        result["--crest-sidebar-favicon-minimum-radius"] = `${DesignLayout.sidebarFaviconMinimumRadius}px`;
        result["--crest-sidebar-favicon-radius-ratio"] = String(DesignLayout.sidebarFaviconRadiusRatio);
        result["--crest-sidebar-radius-default"] = `${AppearanceNumber.cornerRadius.standard}px`;
        result["--crest-pinned-accent-border"] = `${this.tokens.layout.pinnedAccentBorderWidth}px`;
        for (const role of DesignOpacity.all) {
            result[`--crest-opacity-${DesignStylesheet.kebab(role.name)}`] = `${role.alpha}`;
        }
        result["--crest-opacity-disabled-glyph"] = `${DesignOpacity.disabled.alpha}`;
        return result;
    }

    private surfaceVariables(result: Record<string, string>): void {
        const line = DesignBrandTheme.line;
        const { light, dark } = this.tokens.brandTheme.surface;
        result["--crest-line-light"] =
            `rgb(${line.light.red} ${line.light.green} ${line.light.blue} / ${line.lightAlpha})`;
        result["--crest-line-dark"] = `rgb(${line.dark.red} ${line.dark.green} ${line.dark.blue} / ${line.darkAlpha})`;

        for (const role of DesignElevation.all) {
            const { red, green, blue } = role.color;
            const shadow = `${role.x}px ${role.y}px ${role.radius * 2}px rgb(${red} ${green} ${blue} / ${role.opacity})`;
            result[`--crest-elevation-${DesignStylesheet.kebab(role.name)}`] = role.staysUnderReducedTransparency
                ? shadow
                : `var(--crest-translucent-shadow, ${shadow})`;
        }

        for (const material of DesktopMaterial.all) {
            const prefix = DesignStylesheet.materialPrefix(material.name);
            result[`${prefix}-light`] = `var(--crest-solid-light, rgb(${light.join(" ")} / ${material.lightOpacity}))`;
            result[`${prefix}-dark`] = `var(--crest-solid-dark, rgb(${dark.join(" ")} / ${material.darkOpacity}))`;
            result[`${prefix}-filter`] = `var(--crest-no-backdrop, blur(${material.blur}px))`;
            result[`${prefix}-edge-light`] = "var(--crest-line-light)";
            result[`${prefix}-edge-dark`] = "var(--crest-line-dark)";
            result[`${prefix}-shadow`] = `var(--crest-elevation-${DesignStylesheet.kebab(material.elevation.name)})`;
        }
    }

    /** The prefix for the colors and filter of a material generated by this stylesheet. */
    public static materialPrefix(name: string): string {
        return `--crest-material-${DesignStylesheet.kebab(name)}`;
    }

    private static kebab(name: string): string {
        return name.replace(/[A-Z]/g, (letter) => `-${letter.toLowerCase()}`);
    }

    // #endregion
}
