import { AppearanceNumber, DesignGlyph, DesignMotion, DesignTypography } from "@crest/contracts";

import { DesktopTypography } from "./DesktopTypography";
import { type MotionEaseKeyword, MotionEaseName } from "./MotionEaseName";
import type { Spring } from "./SpringMotion";

// #region Types

/** A timed easing transition in seconds. */
export interface EasedMotion {
    readonly duration: number;
    readonly ease: MotionEaseKeyword;
}

/** A spring transition that waits `delay` seconds before starting. */
export interface DelayedSpring extends Spring {
    readonly delay: number;
}

/** Typography font stacks and shared display measures exported by `@crest/design`. */
export interface TypographyTokens {
    readonly system: string;
    readonly display: string;
    readonly displayWeight: number;
    readonly roles: readonly DesktopTypography[];
}

/** Motion springs and timed curves exported by `@crest/design`. */
export interface MotionTokens {
    readonly press: EasedMotion;
    readonly surface: EasedMotion;
    readonly sidebarScrollBubble: EasedMotion;
    readonly hover: EasedMotion;
    readonly selection: EasedMotion;
    readonly colorPop: Spring;
    readonly step: Spring;
    readonly collection: Spring;
    readonly dragPreview: Spring;
    readonly dragSource: Spring;
    readonly navigation: Spring;
    readonly chrome: Spring;
    readonly sidebarMorph: Spring;
    readonly addressEdit: Spring;
    readonly addressResultsDismissalSpeed: number;
    readonly leftAddressEditSpeed: number;
    readonly floatingPane: Spring;
    readonly sidebarDrawer: Spring;
    readonly sidebarDockApproach: Spring;
    readonly sidebarDockAttachment: Spring;
    readonly sidebarReveal: Spring;
    readonly sidebarRetreat: Spring;
    readonly spaceShortcutSidebarHold: number;
    readonly sidebarRevealZonePreview: EasedMotion & { readonly delay: number };
    readonly tabPreview: Spring;
    readonly toolbar: Spring;
    readonly feedbackPresentation: Spring;
    readonly dismissal: EasedMotion;
    readonly disclosure: Spring;
    readonly spaceSwipe: Spring;
    readonly spacePager: {
        readonly duration: number;
        readonly firstControlX: number;
        readonly firstControlY: number;
        readonly secondControlX: number;
        readonly secondControlY: number;
    };
    readonly scrollAlignment: Spring;
    readonly styleChange: EasedMotion;
    readonly peekEntrance: Spring;
    readonly peekDismissal: Spring;
    readonly palette: EasedMotion;
    readonly recovery: EasedMotion;
    readonly contentReveal: EasedMotion;
    readonly addressSwapOut: EasedMotion;
    readonly addressSwapIn: DelayedSpring;
    readonly contentNavigation: Spring;
    readonly utilityFanReveal: Spring;
    readonly onboardingStep: Spring;
    readonly onboardingSheet: Spring;
    readonly onboardingBackdropChange: EasedMotion;
    readonly onboardingHandOver: Spring;
    readonly setupChips: Spring;
    readonly setupChipFeedback: Spring;
    readonly guideChapter: EasedMotion;
    readonly guideStage: Spring;
    readonly loadingProgress: Spring;
    readonly downloadFlightAppearance: EasedMotion;
    readonly downloadFlightTravel: EasedMotion & { readonly delay: number };
    readonly contentState: Spring;
    readonly controlState: EasedMotion;
    readonly reloadTurn: EasedMotion;
    readonly stopSettle: EasedMotion;
    readonly paletteOpening: Spring;
    /** `CrestMotion.reducedMotionFade`: what a motion becomes where the person asked for less. */
    readonly reducedMotionFade: EasedMotion;
    /** `CrestMotion.spaceManagerCrossfadeSpring`: the window into the Space manager and back. */
    readonly spaceManagerCrossfade: Spring;
    /** `CrestMotion.spaceManagerGatherTransition`: a Space's settings going from beside its card. */
    readonly spaceManagerGather: EasedMotion;
    /** `CrestMotion.spaceBoardDealSpring`: each card's slide onto the Space manager's board. */
    readonly spaceBoardDeal: Spring;
    /** `CrestMotion.spaceBoardDealStagger`: how long, in seconds, each card waits after the one before it. */
    readonly spaceBoardDealStagger: number;
    /** `CrestMotion.spaceManagerFocus`: a card moving to and from its Space's settings. */
    readonly spaceManagerFocus: Spring;
    /** `CrestMotion.spaceManagerSettingsDelay`: how long, in seconds, a Space's settings wait for their card. */
    readonly spaceManagerSettingsDelay: number;
    readonly stopSymbolDelay: number;
    readonly completionHold: number;
    readonly completionSweep: number;
}

// #endregion

/**
 * The core's generated motions, glyphs and type as the desktop interface draws
 * them: in seconds, in SVG units and on Windows font stacks. Everything else is
 * read from the generated sets themselves.
 */
export class DesignTokens {
    // #region Static Variables

    public static readonly shared = new DesignTokens();

    // #endregion

    // #region Variables

    /** `CrestTypography`: platform text face for body copy and bundled Allo for display roles. */
    public readonly typography: TypographyTokens;

    /** Toolbar, row, menu and badge measures projected to SVG viewbox units. */
    public readonly glyphs = Object.freeze({
        toolbar: DesignTokens.glyph(DesignGlyph.toolbar),
        row: DesignTokens.glyph(DesignGlyph.row),
        menu: DesignTokens.glyph(DesignGlyph.menu),
        menuAccessory: DesignTokens.glyph(DesignGlyph.menuAccessory),
        badge: DesignTokens.glyph(DesignGlyph.badge),
        compactControl: DesignTokens.glyph(DesignGlyph.compactControl),
        rowClose: DesignTokens.glyph(DesignGlyph.rowClose),
        tabStatusMark: DesignTokens.glyph(DesignGlyph.tabStatusMark),
        paletteSearch: DesignTokens.glyph(DesignGlyph.paletteSearch),
        paletteResult: DesignTokens.glyph(DesignGlyph.paletteResult),
        paletteIntent: DesignTokens.glyph(DesignGlyph.paletteIntent),
        paletteFavicon: DesignTokens.glyph(DesignGlyph.paletteFavicon),
        addressSecurity: DesignTokens.glyph(DesignGlyph.addressSecurity),
    });

    /** `CrestMotion`'s starting scale for a surface that grows into view. */
    public readonly entranceScale: number;

    /** `BrowserSidebarSlide` scales every sidebar phase by the chosen reveal length (160 ms by default). */
    public readonly sidebarSlideDefault: number;

    /** `CrestMotion` springs and timing curves shared with the native interface. */
    public readonly motion: MotionTokens;

    private readonly sidebarSpeedRatio: number;

    // #endregion

    // #region Constructors

    /** Builds every frozen design token collection from the core's generated contracts. */
    public constructor() {
        this.entranceScale = DesignMotion.entranceScale;
        this.sidebarSlideDefault = AppearanceNumber.sidebarSlideLength.standard;
        this.sidebarSpeedRatio = this.sidebarSlideDefault / DesignMotion.sidebarSlideStandardMilliseconds;

        this.typography = Object.freeze({
            system: DesktopTypography.text,
            display: DesktopTypography.display,
            displayWeight: DesignTypography.displayWeight,
            roles: DesktopTypography.all,
        });

        this.motion = Object.freeze({
            press: this.eased(DesignMotion.press),
            surface: this.eased(DesignMotion.surface),
            sidebarScrollBubble: this.eased(DesignMotion.sidebarScrollBubble),
            hover: this.eased(DesignMotion.hover),
            selection: this.eased(DesignMotion.selection),
            colorPop: this.spring(DesignMotion.colorPop),
            step: this.spring(DesignMotion.step),
            collection: this.spring(DesignMotion.collection),
            dragPreview: this.spring(DesignMotion.dragPreview),
            dragSource: this.spring(DesignMotion.dragSource),
            navigation: this.spring(DesignMotion.navigation),
            chrome: this.spring(DesignMotion.chrome),
            sidebarMorph: this.spring(DesignMotion.sidebarMorph),
            addressEdit: this.spring(DesignMotion.addressEdit),
            addressResultsDismissalSpeed: DesignMotion.addressResultsDismissalSpeed,
            leftAddressEditSpeed: DesignMotion.leftAddressEditSpeed,
            floatingPane: this.spring(DesignMotion.floatingPane),
            sidebarDrawer: this.spring(DesignMotion.sidebarDrawer),
            sidebarDockApproach: this.spring(DesignMotion.sidebarDockApproach),
            sidebarDockAttachment: this.spring(DesignMotion.sidebarDockAttachment),
            sidebarReveal: this.spring(DesignMotion.sidebarReveal),
            sidebarRetreat: this.spring(DesignMotion.sidebarRetreat),
            spaceShortcutSidebarHold: DesignMotion.spaceShortcutSidebarHoldMilliseconds / 1000,
            sidebarRevealZonePreview: {
                ...this.eased(DesignMotion.sidebarRevealZonePreview),
                delay: (DesignMotion.sidebarRevealZonePreview.delayMilliseconds ?? 0) / 1000,
            },
            tabPreview: this.spring(DesignMotion.tabPreview),
            toolbar: this.spring(DesignMotion.toolbar),
            feedbackPresentation: this.spring(DesignMotion.feedbackPresentation),
            dismissal: this.eased(DesignMotion.dismissal),
            disclosure: this.spring(DesignMotion.disclosure),
            spaceSwipe: this.spring(DesignMotion.spaceSwipe),
            spacePager: {
                duration: DesignMotion.spaceSwipe.durationMilliseconds / 1000,
                firstControlX: DesignMotion.spacePagerFirstControlX,
                firstControlY: DesignMotion.spacePagerFirstControlY,
                secondControlX: DesignMotion.spacePagerSecondControlX,
                secondControlY: DesignMotion.spacePagerSecondControlY,
            },
            scrollAlignment: this.spring(DesignMotion.scrollAlignment),
            styleChange: this.eased(DesignMotion.styleChange),
            peekEntrance: this.spring(DesignMotion.desktopPeekEntrance),
            peekDismissal: this.spring(DesignMotion.peekDismissal),
            palette: this.eased(DesignMotion.palette),
            recovery: this.eased(DesignMotion.recovery),
            contentReveal: this.eased(DesignMotion.contentReveal),
            addressSwapOut: this.eased(DesignMotion.addressSwapOut),
            addressSwapIn: this.delayedSpring(DesignMotion.addressSwapIn),
            contentNavigation: this.spring(DesignMotion.contentNavigation),
            loadingProgress: this.spring(DesignMotion.loadingProgress),
            downloadFlightAppearance: this.eased(DesignMotion.downloadFlightAppearance),
            downloadFlightTravel: {
                ...this.eased(DesignMotion.downloadFlightTravel),
                delay: (DesignMotion.downloadFlightTravel.delayMilliseconds ?? 0) / 1000,
            },
            contentState: this.spring(DesignMotion.contentState),
            controlState: this.eased(DesignMotion.controlState),
            reloadTurn: this.eased(DesignMotion.reloadTurn),
            stopSettle: this.eased(DesignMotion.stopSettle),
            paletteOpening: this.spring(DesignMotion.paletteOpening),
            reducedMotionFade: this.eased(DesignMotion.reducedMotionFade),
            spaceManagerCrossfade: this.spring(DesignMotion.spaceManagerCrossfade),
            spaceManagerGather: this.eased(DesignMotion.spaceManagerGather),
            spaceBoardDeal: this.spring(DesignMotion.spaceBoardDeal),
            spaceBoardDealStagger: DesignMotion.spaceBoardDealStaggerMilliseconds / 1000,
            spaceManagerFocus: this.spring(DesignMotion.spaceManagerFocus),
            spaceManagerSettingsDelay: DesignMotion.spaceManagerSettingsDelayMilliseconds / 1000,
            stopSymbolDelay: DesignMotion.stopSymbolDelayMilliseconds,
            completionHold: DesignMotion.completionHoldMilliseconds,
            completionSweep: DesignMotion.completionSweepMilliseconds,
            utilityFanReveal: this.spring(DesignMotion.utilityFanReveal),
            onboardingStep: this.spring(DesignMotion.onboardingStep),
            onboardingSheet: this.spring(DesignMotion.onboardingSheet),
            onboardingBackdropChange: this.eased(DesignMotion.onboardingBackdropChange),
            onboardingHandOver: this.spring(DesignMotion.onboardingHandOver),
            setupChips: this.spring(DesignMotion.setupChips),
            setupChipFeedback: this.spring(DesignMotion.setupChipFeedback),
            guideChapter: this.eased(DesignMotion.guideChapter),
            guideStage: this.spring(DesignMotion.guideStage),
        });
    }

    // #endregion

    // #region Actions - Projection

    private static glyph(role: DesignGlyph): { readonly size: number; readonly strokeWidth: number } {
        // Outline vectors have a 24-unit grid. Regular and semibold follow
        // the optical weight of the sidebar labels they sit beside.
        return Object.freeze({ size: role.size, strokeWidth: role.weight / 400 + 0.75 });
    }

    private spring(token: DesignMotion): Spring {
        if (token.bounce === null) {
            throw new Error(`DesignMotion.${token.name} has no spring bounce.`);
        }
        const seconds = token.durationMilliseconds / 1000;
        const visualDuration = token.scalesWithSidebarSlide ? seconds * this.sidebarSpeedRatio : seconds;
        return { type: "spring", visualDuration, bounce: token.bounce };
    }

    private delayedSpring(token: DesignMotion): DelayedSpring {
        const base = this.spring(token);
        const delay = (token.delayMilliseconds ?? 0) / 1000;
        return { type: base.type, visualDuration: base.visualDuration, bounce: base.bounce, delay };
    }

    private eased(token: DesignMotion): EasedMotion {
        if (token.ease === null) {
            throw new Error(`DesignMotion.${token.name} has no easing curve.`);
        }
        return { duration: token.durationMilliseconds / 1000, ease: MotionEaseName.of(token.ease) };
    }

    // #endregion
}
