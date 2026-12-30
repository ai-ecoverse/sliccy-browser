import SwiftUI

/// Shared motion roles for Crest-authored transitions, as SwiftUI and Core
/// Animation play them.
///
/// The core's `DesignMotion` holds each role's length and curve and says what
/// it is for; a new role starts there. Crest names motion by semantic role so
/// chrome, flows, controls, and collection interactions never invent their own
/// pacing. Anything longer belongs to native, system-owned motion.
///
/// Never apply these animations directly, so the system's Reduce Motion
/// setting can drop them entirely. An action plays its changes through
/// `perform(_:_:)`, which reads the setting itself:
///
/// ```swift
/// CrestMotion.perform(.collection) { move(dragged, target) }
/// ```
///
/// A view's own animation goes through `Animation.unlessReducingMotion(_:)`:
///
/// ```swift
/// .animation(
///     CrestMotion.navigation.unlessReducingMotion(reduceMotion),
///     value: selection
/// )
/// ```
enum CrestMotion {
    /// How large a card, preview or control starts when it appears in
    /// place, as a share of its own size. It grows the rest of the way as it
    /// fades in, a small, quick change rather than growth out of a point.
    static let entranceScale = CGFloat(DesignMotion.entranceScale)

    // MARK: - Animations

    static let press = DesignMotion.press.animation
    static let developerPress = DesignMotion.developerPress.animation
    static let surface = DesignMotion.surface.animation
    static let hover = DesignMotion.hover.animation
    static let selection = DesignMotion.selection.animation
    static let colorPop = DesignMotion.colorPop.animation
    static let styleChange = DesignMotion.styleChange.animation
    static let controlState = DesignMotion.controlState.animation
    static let contentState = DesignMotion.contentState.animation
    static let contentReveal = DesignMotion.contentReveal.animation
    static let palette = DesignMotion.palette.animation
    static let paletteOpening = DesignMotion.paletteOpening.animation
    static let recovery = DesignMotion.recovery.animation
    static let stopSettle = DesignMotion.stopSettle.animation
    static let lateStopTurn = DesignMotionEase.easeOut.animation(duration: DesignMotion.stopSettle.duration)
    static let lateReloadFade = DesignMotionEase.easeOut.animation(duration: DesignMotion.surface.duration)
    private static let reloadFinishDuration = seconds(DesignMotion.reloadFinishMilliseconds)
    // Match angular velocity where the arrow enters its last quarter-turn.
    static let reloadTurn = Animation.timingCurve(
        0.33, 0, 0.67, 0.72, duration: DesignMotion.reloadTurn.duration - reloadFinishDuration)
    static let reloadFinish = Animation.timingCurve(0.33, 0.60, 0.67, 1, duration: reloadFinishDuration)
    static let loadingProgress = DesignMotion.loadingProgress.animation
    static let feedbackPresentation = DesignMotion.feedbackPresentation.animation
    static let dismissal = DesignMotion.dismissal.animation
    /// The fade Reduce Motion keeps in place of a slide. Unlike the other
    /// roles it is meant for Reduce Motion, so it is used as it is.
    static let reducedMotionFade = DesignMotion.reducedMotionFade.animation

    static let step = DesignMotion.step.animation
    static let onboardingStep = DesignMotion.onboardingStep.animation
    static let onboardingPresentation = DesignMotion.onboardingPresentation.animation
    static let onboardingBackdropChange = DesignMotion.onboardingBackdropChange.animation
    static let onboardingSheet = DesignMotion.onboardingSheet.animation
    static let onboardingHandOver = DesignMotion.onboardingHandOver.animation
    static let setupChips = DesignMotion.setupChips.animation
    static let setupChipFeedback = DesignMotion.setupChipFeedback.animation
    static let guideChapter = DesignMotion.guideChapter.animation
    static let guideStage = DesignMotion.guideStage.animation

    static let navigation = DesignMotion.navigation.animation
    static let contentNavigation = DesignMotion.contentNavigation.animation
    static let scrollAlignment = DesignMotion.scrollAlignment.animation
    static let sidebarScrollBubble = DesignMotion.sidebarScrollBubble.animation
    static let chrome = DesignMotion.chrome.animation
    static let toolbar = DesignMotion.toolbar.animation
    static let floatingPane = DesignMotion.floatingPane.animation
    static let sidebarMorph = DesignMotion.sidebarMorph.animation
    static let sidebarDockAttachment = DesignMotion.sidebarDockAttachment.animation
    static let sidebarRetreat = DesignMotion.sidebarRetreat.animation
    static let spaceSwipe = DesignMotion.spaceSwipe.animation
    static let addressEdit = DesignMotion.addressEdit.animation
    static let leftAddressEdit = addressEdit.speed(DesignMotion.leftAddressEditSpeed)
    static let addressResultsDismissal = dismissal.speed(DesignMotion.addressResultsDismissalSpeed)
    static let addressSwap = DesignMotion.addressSwap.animation
    static let addressSwapOut = DesignMotion.addressSwapOut.animation
    static let addressSwapIn = DesignMotion.addressSwapIn.animation

    static let collection = DesignMotion.collection.animation
    static let disclosure = DesignMotion.disclosure.animation
    static let dragPreview = DesignMotion.dragPreview.animation
    static let dragSource = DesignMotion.dragSource.animation
    static let dragReorder = DesignMotion.dragReorder.animation
    static let selectionGlide = DesignMotion.selectionGlide.animation
    static let utilityFanReveal = DesignMotion.utilityFanReveal.animation
    static let spaceManagerFocus = DesignMotion.spaceManagerFocus.animation
    static let tabPreview = DesignMotion.tabPreview.animation
    static let downloadFlightAppearance = DesignMotion.downloadFlightAppearance.animation
    static let downloadFlightTravel = DesignMotion.downloadFlightTravel.animation

    static let peekEntrance = DesignMotion.peekEntrance.animation
    static let quickPeekEntrance = DesignMotion.peekScrim.animation
    static let peekDismissal = DesignMotion.peekDismissal.animation
    static let peekLinkMenu = DesignMotion.peekLinkMenu.animation

    static let plateMorph = plate(milliseconds: DesignMotion.plateMorphMilliseconds)
    static let plateRowsOut = DesignMotion.plateRowsOut.animation
    static let plateSelection = DesignMotion.plateSelection.animation
    private static let plateRow = plate(milliseconds: DesignMotion.plateRowInMilliseconds)
    private static let plateRowStagger = seconds(DesignMotion.plateRowStaggerMilliseconds)

    // MARK: - Springs

    // For the Mac's stage, its native sidebar list and its layout editor,
    // which play them with Core Animation rather than SwiftUI.

    static let quickPeekEntranceSpring = DesignMotion.peekScrim.spring
    static let chromeSpring = DesignMotion.chrome.spring
    static let sidebarMorphSpring = DesignMotion.sidebarMorph.spring
    static let spaceSwipeSpring = DesignMotion.spaceSwipe.spring
    static let collectionSpring = DesignMotion.collection.spring
    static let disclosureSpring = DesignMotion.disclosure.spring
    static let dragReorderSpring = DesignMotion.dragReorder.spring
    static let selectionGlideSpring = DesignMotion.selectionGlide.spring
    static let spaceBoardDealSpring = DesignMotion.spaceBoardDeal.spring
    static let spaceManagerCrossfadeSpring = DesignMotion.spaceManagerCrossfade.spring
    static let spaceManagerFocusSpring = DesignMotion.spaceManagerFocus.spring
    static let tabPreviewSpring = DesignMotion.tabPreview.spring

    // MARK: - Lengths

    // For what times itself against a role rather than playing its animation.

    static let hoverTransition = DesignMotion.hover.duration
    static let collectionTransition = DesignMotion.collection.duration
    static let disclosureTransition = DesignMotion.disclosure.duration
    static let dragSourceTransition = DesignMotion.dragSource.duration
    static let selectionGlideTransition = DesignMotion.selectionGlide.duration
    static let chromeTransition = DesignMotion.chrome.duration
    static let sidebarMorphTransition = DesignMotion.sidebarMorph.duration
    static let floatingPaneTransition = DesignMotion.floatingPane.duration
    static let spaceSwipeTransition = DesignMotion.spaceSwipe.duration
    static let dismissalTransition = DesignMotion.dismissal.duration
    static let contentRevealTransition = DesignMotion.contentReveal.duration
    static let loadingProgressTransition = DesignMotion.loadingProgress.duration
    static let paletteTransition = DesignMotion.palette.duration
    static let reducedMotionFadeTransition = DesignMotion.reducedMotionFade.duration
    static let utilityFanRevealTransition = DesignMotion.utilityFanReveal.duration
    static let onboardingHandOverTransition = DesignMotion.onboardingHandOver.duration
    static let spaceManagerGatherTransition = DesignMotion.spaceManagerGather.duration
    static let plateRowsOutTransition = DesignMotion.plateRowsOut.duration
    static let plateMorphTransition = seconds(DesignMotion.plateMorphMilliseconds)
    static let wheelScrollTransition = seconds(DesignMotion.wheelScrollMilliseconds)
    static let boundaryShakeTransition = seconds(DesignMotion.boundaryShakeMilliseconds)
    static let loadingShimmerTransition = seconds(DesignMotion.pageLoadingShimmerMilliseconds)

    // MARK: - Waits

    static let longPressRecognitionDelay = seconds(DesignMotion.longPressMilliseconds)
    static let spaceBoardDealStagger = seconds(DesignMotion.spaceBoardDealStaggerMilliseconds)
    static let spaceManagerSettingsDelay = seconds(DesignMotion.spaceManagerSettingsDelayMilliseconds)
    static let spaceShortcutSidebarHold = Duration.milliseconds(DesignMotion.spaceShortcutSidebarHoldMilliseconds)
    static let stopSymbolDelay = Duration.milliseconds(DesignMotion.stopSymbolDelayMilliseconds)
    static let reloadPressRest = Duration.milliseconds(DesignMotion.reloadPressRestMilliseconds)
    static let loadingCueDelay = Duration.milliseconds(DesignMotion.pageLoadingCueMilliseconds)

    // MARK: - Actions - Playing

    /// Makes `changes` with `motion`, or at once while the system asks to
    /// reduce motion. It reads the setting itself, so an action that moves
    /// something can't forget it.
    @MainActor
    static func perform(_ motion: DesignMotion, _ changes: () -> Void) {
        withAnimation(motion.animation.unlessReducingMotion(reducesMotion), changes)
    }

    @MainActor private static var reducesMotion: Bool {
        #if os(macOS)
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
            UIAccessibility.isReduceMotionEnabled
        #endif
    }

    // MARK: - Actions - Plates

    /// A plate's row settling in, `index` rows from the control.
    static func plateRowIn(_ index: Int) -> Animation {
        plateRow.delay(Double(index) * plateRowStagger)
    }

    private static func plate(milliseconds: Int) -> Animation {
        .timingCurve(
            DesignMotion.plateFirstControlX, DesignMotion.plateFirstControlY,
            DesignMotion.plateSecondControlX, DesignMotion.plateSecondControlY,
            duration: seconds(milliseconds))
    }

    private static func seconds(_ milliseconds: Int) -> TimeInterval {
        Double(milliseconds) / 1000
    }
}
