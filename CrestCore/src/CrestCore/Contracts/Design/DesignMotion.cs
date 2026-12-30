namespace CrestCore.Contracts;

/// Shared motion roles for Crest-authored transitions: spring parameters
/// (visual duration in milliseconds and bounce) or timed curve durations and
/// easing curves. Each platform renders these parameters with its native
/// animation system. `All` is append-only.
public sealed class DesignMotion {
    #region Static Variables

    /// The shorter travel from a left-aligned address to its editing position.
    public const double LeftAddressEditSpeed = 1.5;

    /// The suggestion list closes alongside the returning address.
    public const double AddressResultsDismissalSpeed = 1.25;

    /// Starting scale for a card, preview or control that grows into view in place.
    public const double EntranceScale = 0.8;

    /// The scale a filled Crest button draws while pressed.
    public const double ButtonPressedScale = 0.975;

    /// The scale of the sidebar's jump button when it is out of view.
    public const double SidebarScrollBubbleHiddenScale = 0.5;

    /// How much of the visible list the sidebar's jump button advances.
    public const double SidebarScrollPageShare = 0.85;

    /// How long the sidebar scroll affordance stays hidden when scrolling ends.
    public const int SidebarScrollIdleMilliseconds = 600;

    /// Scale of a sidebar row when it lifts away from its list.
    public const double SidebarLiftScale = 1.04;

    /// Seconds between the audio visualizer's measured poses.
    public const double EqualizerMeasureSeconds = 1.0 / 15;

    /// Seconds in the audio visualizer's fallback cycle.
    public const double EqualizerCycleSeconds = 2.4;

    /// Poses in the audio visualizer's fallback cycle.
    public const int EqualizerCyclePoses = 8;

    /// Reference length in milliseconds of the sidebar reveal slide against
    /// which sidebar-slide motions scale from `AppearanceNumber.SidebarSlideLength`.
    public const int SidebarSlideStandardMilliseconds = 180;

    /// The hold before a keyboard Space change lets an undocked sidebar retreat.
    public const int SpaceShortcutSidebarHoldMilliseconds = 1200;

    /// How long the pointer rests on a row before the first preview appears.
    public const int PreviewRestMilliseconds = 500;

    /// How long the pointer rests on the next row before a visible preview moves.
    public const int PreviewMoveMilliseconds = 120;

    /// How long a visible preview waits while the pointer aims to enter it.
    public const int PreviewAimMilliseconds = 350;

    /// How long a preview stays after the pointer leaves its row and card.
    public const int PreviewLeaveMilliseconds = 150;

    /// How long a carried tab's pointer holds still before the carry rests,
    /// which opens what waits for it: the parts of a bar's chip and of a
    /// row too short for them.
    public const int CarryRestMilliseconds = 500;

    /// How long a carry pauses over the middle of a tab card before the card
    /// opens what the carry makes around it, so passing over opens nothing.
    public const int CarryCardRestMilliseconds = 200;

    /// Desktop pointer dwell before opening a submenu.
    public const int SubmenuRestMilliseconds = 180;

    /// Desktop pointer dwell while crossing rows toward an open submenu.
    public const int SubmenuAimMilliseconds = 350;

    /// The control points of the measured SpacePagerSettlement curve.
    public const double SpacePagerFirstControlX = 0.27;
    public const double SpacePagerFirstControlY = 1;
    public const double SpacePagerSecondControlX = 0.18;
    public const double SpacePagerSecondControlY = 1;

    /// The hold that tells a long press from a tap: as long as the system waits before it opens a menu.
    public const int LongPressMilliseconds = 500;

    /// How long a mouse wheel's tick eases a list to where it scrolls. Ticks
    /// that come sooner run on together as one scroll.
    public const int WheelScrollMilliseconds = 180;

    /// How long a control shakes to show a swipe has nowhere further to go.
    public const int BoundaryShakeMilliseconds = 300;

    /// How long a control's own plate, such as the Space Selector's, takes to
    /// grow into the list it opens, and to fold back.
    public const int PlateMorphMilliseconds = 360;

    /// How long each of a growing plate's rows takes to settle in.
    public const int PlateRowInMilliseconds = 270;

    /// How long after the row before it each of a growing plate's rows comes in, nearest the control first.
    public const int PlateRowStaggerMilliseconds = 16;

    /// The control points of the curve a plate and its rows move on.
    public const double PlateFirstControlX = 0.32;
    public const double PlateFirstControlY = 0.72;
    public const double PlateSecondControlX = 0;
    public const double PlateSecondControlY = 1;

    /// Default bounce of SwiftUI's snappy spring preset.
    public const double SnappyBounce = 0.15;

    /// Default bounce of SwiftUI's smooth (critically damped) spring preset.
    public const double SmoothBounce = 0;

    /// A control acknowledging a press.
    public static readonly DesignMotion Press = new(
        name: "press", durationMilliseconds: 100, ease: DesignMotionEase.EaseOut);

    /// Hover and selection changes on compact interactive surfaces.
    public static readonly DesignMotion Surface = new(
        name: "surface", durationMilliseconds: 100, ease: DesignMotionEase.EaseInOut);

    /// Hover feedback for sidebar rows.
    public static readonly DesignMotion Hover = new(
        name: "hover", durationMilliseconds: 100, ease: DesignMotionEase.EaseInOut);

    /// Choosing one of a few, such as a color wheel's handle, and controls coming with it.
    public static readonly DesignMotion Selection = new(
        name: "selection", durationMilliseconds: 150, ease: DesignMotionEase.EaseInOut);

    /// A color popping in or out, or springing to where it was put.
    public static readonly DesignMotion ColorPop = new(
        name: "colorPop", durationMilliseconds: 300, bounce: 0.3);

    /// Advancing or retreating a step in a multi-step flow.
    public static readonly DesignMotion Step = new(
        name: "step", durationMilliseconds: 220, bounce: SnappyBounce);

    /// Inserting, removing, or reordering items in a collection.
    public static readonly DesignMotion Collection = new(
        name: "collection", durationMilliseconds: 170, bounce: SnappyBounce);

    /// Morphing the content represented by an active drag preview.
    public static readonly DesignMotion DragPreview = new(
        name: "dragPreview", durationMilliseconds: 140, bounce: SmoothBounce);

    /// Rows making room or closing up as a row comes or goes.
    public static readonly DesignMotion DragSource = new(
        name: "dragSource", durationMilliseconds: 150, bounce: SnappyBounce);

    /// Selecting a destination or changing a window's browsing mode.
    public static readonly DesignMotion Navigation = new(
        name: "navigation", durationMilliseconds: 200, bounce: SnappyBounce);

    /// Showing or hiding the app's primary browser chrome.
    public static readonly DesignMotion Chrome = new(
        name: "chrome", durationMilliseconds: 200, bounce: SmoothBounce);

    /// Handing the sidebar surface between its docked and floating placements.
    public static readonly DesignMotion SidebarMorph = new(
        name: "sidebarMorph", durationMilliseconds: 210, bounce: SmoothBounce);

    /// Showing or changing a secondary pane layered over browser chrome.
    public static readonly DesignMotion FloatingPane = new(
        name: "floatingPane", durationMilliseconds: 180, bounce: SmoothBounce);

    /// Sliding the docked sidebar drawer open or closed, scaled by the chosen sidebar slide length.
    public static readonly DesignMotion SidebarDrawer = new(
        name: "sidebarDrawer", durationMilliseconds: 210, bounce: SmoothBounce, scalesWithSidebarSlide: true);

    /// Moving the page aside before a floating sidebar takes its seat, scaled by the chosen sidebar slide length.
    public static readonly DesignMotion SidebarDockApproach = new(
        name: "sidebarDockApproach", durationMilliseconds: 160, bounce: SmoothBounce, scalesWithSidebarSlide: true);

    /// The floating sidebar's short last step into its seat, scaled by the chosen sidebar slide length.
    public static readonly DesignMotion SidebarDockAttachment = new(
        name: "sidebarDockAttachment", durationMilliseconds: 120, bounce: SmoothBounce, scalesWithSidebarSlide: true);

    /// Sliding a hidden sidebar out over the page, scaled by the chosen sidebar slide length.
    public static readonly DesignMotion SidebarReveal = new(
        name: "sidebarReveal", durationMilliseconds: 180, bounce: SmoothBounce, scalesWithSidebarSlide: true);

    /// Letting an undocked sidebar retreat after pointer interaction ends, scaled by the chosen sidebar slide length.
    public static readonly DesignMotion SidebarRetreat = new(
        name: "sidebarRetreat", durationMilliseconds: 220, bounce: SmoothBounce, scalesWithSidebarSlide: true);

    /// Opening a hover tab preview card.
    public static readonly DesignMotion TabPreview = new(
        name: "tabPreview", durationMilliseconds: 220, bounce: 0.12);

    /// Showing or hiding compact toolbars within web content.
    public static readonly DesignMotion Toolbar = new(
        name: "toolbar", durationMilliseconds: 180, bounce: SnappyBounce);

    /// Presenting transient confirmation feedback in browser chrome.
    public static readonly DesignMotion FeedbackPresentation = new(
        name: "feedbackPresentation", durationMilliseconds: 160, bounce: SnappyBounce);

    /// Removing transient feedback or secondary chrome.
    public static readonly DesignMotion Dismissal = new(
        name: "dismissal", durationMilliseconds: 140, ease: DesignMotionEase.EaseOut);

    /// Expanding or collapsing a sidebar disclosure group.
    public static readonly DesignMotion Disclosure = new(
        name: "disclosure", durationMilliseconds: 160, bounce: SnappyBounce);

    /// Settling an interactive horizontal Space swipe.
    public static readonly DesignMotion SpaceSwipe = new(
        name: "spaceSwipe", durationMilliseconds: 200, bounce: SnappyBounce);

    /// Aligning a chosen item within a scrolling picker.
    public static readonly DesignMotion ScrollAlignment = new(
        name: "scrollAlignment", durationMilliseconds: 200, bounce: SnappyBounce);

    /// A change of style, such as Space icons turning into dots.
    public static readonly DesignMotion StyleChange = new(
        name: "styleChange", durationMilliseconds: 250, ease: DesignMotionEase.EaseInOut);

    /// Growing a held link's Peek out of the link on Apple platforms.
    public static readonly DesignMotion PeekEntrance = new(
        name: "peekEntrance", durationMilliseconds: 200, bounce: 0.2);

    /// A Peek coming in on the desktop interface at the default Peek animation time (240 ms).
    public static readonly DesignMotion DesktopPeekEntrance = new(
        name: "desktopPeekEntrance", durationMilliseconds: 240, bounce: 0.2);

    /// Dismissing a Peek card back into browser chrome.
    public static readonly DesignMotion PeekDismissal = new(
        name: "peekDismissal", durationMilliseconds: 160, bounce: SnappyBounce);

    /// A Peek traveling between its source and its resting place, at the default pace.
    public static readonly DesignMotion PeekTravel = new(
        name: "peekTravel", durationMilliseconds: 240, bounce: 0.16);

    /// The scrim arriving behind a Peek in a pointer window, and a Quick Window's page coming in.
    public static readonly DesignMotion PeekScrim = new(
        name: "peekScrim", durationMilliseconds: 220, bounce: SmoothBounce);

    /// Updating a favicon-derived palette or comparable content state.
    public static readonly DesignMotion Palette = new(
        name: "palette", durationMilliseconds: 140, ease: DesignMotionEase.EaseInOut);

    /// Contents showing on a surface as it arrives, or clearing as it goes.
    public static readonly DesignMotion ContentReveal = new(
        name: "contentReveal", durationMilliseconds: 120, ease: DesignMotionEase.EaseOut);

    /// The old Space's address and site controls popping out of the address field.
    public static readonly DesignMotion AddressSwapOut = new(
        name: "addressSwapOut", durationMilliseconds: 100, ease: DesignMotionEase.EaseIn);

    /// The new Space's address and site controls popping in, starting as the old ones finish.
    public static readonly DesignMotion AddressSwapIn = new(
        name: "addressSwapIn", durationMilliseconds: 280, bounce: 0.25, delayMilliseconds: 70);

    /// Handing visible content from the start page to a destination page.
    public static readonly DesignMotion ContentNavigation = new(
        name: "contentNavigation", durationMilliseconds: 300, bounce: 0.19);

    /// The archive, history and downloads destinations coming out of the lists button.
    public static readonly DesignMotion UtilityFanReveal = new(
        name: "utilityFanReveal", durationMilliseconds: 300, bounce: 0.05);

    /// Setup's pages sliding from one step to the next.
    public static readonly DesignMotion OnboardingStep = new(
        name: "onboardingStep", durationMilliseconds: 260, bounce: SnappyBounce);

    /// Setup's sheet drawing back from the welcome to the steps.
    public static readonly DesignMotion OnboardingSheet = new(
        name: "onboardingSheet", durationMilliseconds: 400, bounce: SmoothBounce);

    /// The room behind Setup's preview taking the shown Space's look.
    public static readonly DesignMotion OnboardingBackdropChange = new(
        name: "onboardingBackdropChange", durationMilliseconds: 250, ease: DesignMotionEase.EaseInOut);

    /// Setup handing over to the browser window it held back.
    public static readonly DesignMotion OnboardingHandOver = new(
        name: "onboardingHandOver", durationMilliseconds: 320, bounce: SmoothBounce);

    /// Setup's step chips as the walk moves: their color, lift and title.
    public static readonly DesignMotion SetupChips = new(
        name: "setupChips", durationMilliseconds: 450, bounce: SmoothBounce);

    /// The Getting Started guide changing chapter: its lessons coming and going.
    public static readonly DesignMotion GuideChapter = new(
        name: "guideChapter", durationMilliseconds: 200, ease: DesignMotionEase.EaseInOut);

    /// The guide's practice window taking its place for a chapter.
    public static readonly DesignMotion GuideStage = new(
        name: "guideStage", durationMilliseconds: 550, bounce: 0.1);

    /// The edge strip stays visible briefly while its width is adjusted, then fades.
    public static readonly DesignMotion SidebarRevealZonePreview = new(
        name: "sidebarRevealZonePreview", durationMilliseconds: 2500, ease: DesignMotionEase.EaseOut,
        delayMilliseconds: 500);

    /// Updating the determinate loading fill in the address field.
    public static readonly DesignMotion LoadingProgress = new(
        name: "loadingProgress", durationMilliseconds: 180, bounce: SmoothBounce);

    /// Replacing a glyph as the content it represents changes.
    public static readonly DesignMotion ContentState = new(
        name: "contentState", durationMilliseconds: 160, bounce: SnappyBounce);

    /// Fading a control between its states.
    public static readonly DesignMotion ControlState = new(
        name: "controlState", durationMilliseconds: 180, ease: DesignMotionEase.EaseInOut);

    /// Turning the reload glyph away from its resting angle.
    public static readonly DesignMotion ReloadTurnOut = new(
        name: "reloadTurnOut", durationMilliseconds: 120, ease: DesignMotionEase.EaseOut);

    /// Bringing the reload glyph back to rest.
    public static readonly DesignMotion ReloadTurnIn = new(
        name: "reloadTurnIn", durationMilliseconds: 120, ease: DesignMotionEase.EaseIn);

    /// Changing how the selected palette result opens.
    public static readonly DesignMotion PaletteOpening = new(
        name: "paletteOpening", durationMilliseconds: 100, bounce: SnappyBounce);

    /// Revealing or hiding technical details after a navigation failure.
    public static readonly DesignMotion Recovery = new(
        name: "recovery", durationMilliseconds: 140, ease: DesignMotionEase.EaseInOut);

    /// A load must be visible this long before the reload glyph changes to stop.
    public const int StopSymbolDelayMilliseconds = 200;

    /// How long the reload button takes no press once it turns to Stop or back, so a double click never stops the
    /// page it started, nor loads again one that finished under the pointer.
    public const int ReloadPressRestMilliseconds = 250;

    /// How long something loads, such as a page or a list, before its loading cue shows, so a load that is over at
    /// once never flashes it.
    public const int PageLoadingCueMilliseconds = 180;

    /// Duration of the single shimmer pass across an initial page's backdrop.
    public const int PageLoadingShimmerMilliseconds = 1320;

    /// How long a first committed document can draw without a contentful paint report.
    public const int PageFirstPaintWaitMilliseconds = 800;

    /// The control points of the sidebar preview's drop landing curve.
    public const double SidebarLandingFirstControlX = 0.16;
    public const double SidebarLandingFirstControlY = 0.72;
    public const double SidebarLandingSecondControlX = 0.28;
    public const double SidebarLandingSecondControlY = 1;

    /// The pause before each sweep across the inline address completion.
    public const int CompletionHoldMilliseconds = 2400;

    /// The time the highlight spends crossing the inline address completion.
    public const int CompletionSweepMilliseconds = 1600;

    /// Setup's paper chips responding to hover and press.
    public static readonly DesignMotion SetupChipFeedback = new(
        name: "setupChipFeedback", durationMilliseconds: 150, bounce: SmoothBounce);

    /// The sidebar's jump button fades and moves into or out of view.
    public static readonly DesignMotion SidebarScrollBubble = new(
        name: "sidebarScrollBubble", durationMilliseconds: 200, ease: DesignMotionEase.EaseInOut);

    /// Fading in the document tile before its download flight.
    public static readonly DesignMotion DownloadFlightAppearance = new(
        name: "downloadFlightAppearance", durationMilliseconds: 140, ease: DesignMotionEase.EaseOut);

    /// The document tile's arc toward the Common Lists button.
    public static readonly DesignMotion DownloadFlightTravel = new(
        name: "downloadFlightTravel", durationMilliseconds: 780, ease: DesignMotionEase.EaseInOut,
        delayMilliseconds: 100);

    /// One turn of the progress ring when the download's length is unknown.
    public const int DownloadProgressRevolutionMilliseconds = 1000;

    /// What a motion becomes where the person asked for less motion.
    public static readonly DesignMotion ReducedMotionFade = new(
        name: "reducedMotionFade", durationMilliseconds: 150, ease: DesignMotionEase.EaseInOut);

    /// The window crossfading into the Space manager and back.
    public static readonly DesignMotion SpaceManagerCrossfade = new(
        name: "spaceManagerCrossfade", durationMilliseconds: 350, bounce: SmoothBounce);

    /// A Space's settings leaving the side of its card.
    public static readonly DesignMotion SpaceManagerGather = new(
        name: "spaceManagerGather", durationMilliseconds: 120, ease: DesignMotionEase.EaseOut);

    /// Each card sliding onto the Space manager's board.
    public static readonly DesignMotion SpaceBoardDeal = new(
        name: "spaceBoardDeal", durationMilliseconds: 550, bounce: 0.12);

    /// A card moving to and from its Space's settings.
    public static readonly DesignMotion SpaceManagerFocus = new(
        name: "spaceManagerFocus", durationMilliseconds: 450, bounce: 0.1);

    /// How long each card waits after the one before it slides onto the Space manager's board.
    public const int SpaceBoardDealStaggerMilliseconds = 30;

    /// How long a Space's settings wait for their card to move aside.
    public const int SpaceManagerSettingsDelayMilliseconds = 120;

    /// A dense developer control acknowledging a press.
    public static readonly DesignMotion DeveloperPress = new(
        name: "developerPress", durationMilliseconds: 120, bounce: SnappyBounce);

    /// Sidebar rows and gaps making room as a lifted item is dragged over them: long enough that rows still glide
    /// the last of the way once the frame that moves them reaches the screen.
    public static readonly DesignMotion DragReorder = new(
        name: "dragReorder", durationMilliseconds: 220, bounce: SmoothBounce);

    /// The sidebar's selection moving from the row it left to the row it took, or into the pill at the list's edge
    /// and back. It comes to rest without passing where it goes, and takes long enough to follow with the eye.
    public static readonly DesignMotion SelectionGlide = new(
        name: "selectionGlide", durationMilliseconds: 260, bounce: SmoothBounce);

    /// A plate's rows fading before it folds back.
    public static readonly DesignMotion PlateRowsOut = new(
        name: "plateRowsOut", durationMilliseconds: 120, ease: DesignMotionEase.EaseOut);

    /// The selection gliding to the row picked in a plate before it folds.
    public static readonly DesignMotion PlateSelection = new(
        name: "plateSelection", durationMilliseconds: 240, bounce: SmoothBounce);

    /// Shrinking a Peek's card into the preview above its link menu, and back.
    public static readonly DesignMotion PeekLinkMenu = new(
        name: "peekLinkMenu", durationMilliseconds: 260, bounce: SmoothBounce);

    /// Setup arriving over the browser window or leaving it.
    public static readonly DesignMotion OnboardingPresentation = new(
        name: "onboardingPresentation", durationMilliseconds: 300, bounce: SnappyBounce);

    /// What stays in the address field as a change of Space swaps the rest, such as the address moving as the
    /// controls beside it come and go.
    public static readonly DesignMotion AddressSwap = new(
        name: "addressSwap", durationMilliseconds: 280, bounce: SnappyBounce);

    /// Settings' sections trading places as one is dragged over another.
    public static readonly DesignMotion SectionReorder = new(
        name: "sectionReorder", durationMilliseconds: 100, bounce: SnappyBounce);

    /// One clockwise revolution of the reload arrow.
    public static readonly DesignMotion ReloadTurn = new(
        name: "reloadTurn", durationMilliseconds: 480, ease: DesignMotionEase.EaseInOut);

    /// The last quarter of the turn, where a waiting Stop can take over.
    public const int ReloadFinishMilliseconds = 200;

    /// The Stop glyph settling at its full size.
    public static readonly DesignMotion StopSettle = new(
        name: "stopSettle", durationMilliseconds: 260, ease: DesignMotionEase.EaseInOut);

    /// The address moving into place for editing or returning to the center of its field.
    public static readonly DesignMotion AddressEdit = new(
        name: "addressEdit", durationMilliseconds: 140, bounce: SmoothBounce);

    /// Every motion token, in wire tag order.
    public static IReadOnlyList<DesignMotion> All { get; } = [
        Press, Surface, Hover, Selection, ColorPop, Step, Collection, DragPreview, DragSource, Navigation, Chrome,
        SidebarMorph, FloatingPane, SidebarDrawer, SidebarDockApproach, SidebarDockAttachment, SidebarReveal,
        SidebarRetreat, TabPreview, Toolbar, FeedbackPresentation, Dismissal, Disclosure, SpaceSwipe, ScrollAlignment,
        StyleChange, PeekEntrance, DesktopPeekEntrance, PeekDismissal, Palette, ContentReveal, AddressSwapOut,
        AddressSwapIn, ContentNavigation, UtilityFanReveal, OnboardingStep, OnboardingSheet, OnboardingBackdropChange,
        OnboardingHandOver, SetupChips, GuideChapter, GuideStage, SidebarRevealZonePreview,
        LoadingProgress, ContentState, ControlState, ReloadTurnOut, ReloadTurnIn, PaletteOpening, SetupChipFeedback,
        Recovery, SidebarScrollBubble, DownloadFlightAppearance, DownloadFlightTravel, PeekTravel, PeekScrim,
        ReducedMotionFade, SpaceManagerCrossfade, SpaceManagerGather, SpaceBoardDeal, SpaceManagerFocus,
        DeveloperPress, DragReorder, SelectionGlide, PlateRowsOut, PlateSelection, PeekLinkMenu,
        OnboardingPresentation, AddressSwap, SectionReorder, ReloadTurn, StopSettle, AddressEdit
    ];

    #endregion

    #region Variables

    /// The token's stable name.
    public string Name { get; }

    /// The fixed duration or spring visual duration, in milliseconds.
    public int DurationMilliseconds { get; }

    /// Spring bounce (0 for critically damped smooth, 0.15 for snappy), or null for an eased curve.
    public double? Bounce { get; }

    /// Easing curve for a timed transition, or null for a spring.
    public DesignMotionEase? Ease { get; }

    /// Delay before the motion starts, in milliseconds, or null when it starts immediately.
    public int? DelayMilliseconds { get; }

    /// Whether the motion scales with the device's chosen sidebar slide length against `SidebarSlideStandardMilliseconds`.
    public bool ScalesWithSidebarSlide { get; }

    #endregion

    #region Constructors

    private DesignMotion(string name, int durationMilliseconds, double? bounce = null, DesignMotionEase? ease = null,
        int? delayMilliseconds = null, bool scalesWithSidebarSlide = false) {
        Name = name;
        DurationMilliseconds = durationMilliseconds;
        Bounce = bounce;
        Ease = ease;
        DelayMilliseconds = delayMilliseconds;
        ScalesWithSidebarSlide = scalesWithSidebarSlide;
    }

    #endregion

    #region Actions - Lookup

    /// The motion token named `name`, or null if none matches.
    public static DesignMotion? Named(string? name) => All.FirstOrDefault(motion => motion.Name == name);

    #endregion
}
