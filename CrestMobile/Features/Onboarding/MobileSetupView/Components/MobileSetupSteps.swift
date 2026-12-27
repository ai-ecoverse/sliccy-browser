import SwiftUI

/// Setup's steps on iPhone and iPad, as a Mac's sheet of paper holds them:
/// the welcome, then each step in turn with the steps as colored chips along
/// the top, the one open now named, and along the bottom Back to the page
/// before and the way on, to the next step or into Crest. Beside an iPad's
/// copy of Crest they lie on the paper it draws. Standing alone, on a phone
/// or an iPad held upright, they draw their own paper, and a Space's page
/// wears the Space's own look, with Preview to see the Space as Crest will
/// show it.
struct MobileSetupSteps: View {
    // MARK: - Variables

    let browser: BrowserStore
    let setup: BrowserManualSetupModel
    let state: SetupFlowState
    let welcome: BrowserOnboardingWelcomeAction
    /// Whether the steps fill the screen with no copy of Crest beside them.
    let standsAlone: Bool
    let errorMessage: String?
    /// Whether setup is finishing, which holds every action.
    let isFinishing: Bool
    /// Whether setup is handing over to Crest, which slides steps standing
    /// alone away over it.
    let isTakingOver: Bool
    @Binding var shownSpaceID: UUID?
    let setUpWithoutCloud: () -> Void
    let startBrowsing: () -> Void
    /// Brings Crest up behind setup, which the last step does once it has
    /// come on, so Crest is ready the moment setup hands over to it.
    let prepareCrest: () -> Void
    let openCrest: () -> Void
    let close: () -> Void

    @State private var draftPreview = BrowserSetupDraftPreview()
    /// The Space Preview shows, while it does.
    @State private var previewedSpace: BrowserSetupPreviewedSpace?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    private var preview: BrowserSessionPreview? {
        draftPreview.preview(of: setup, in: browser)
    }

    private var isLanding: Bool { state.place == .setupWelcomePlace(SetupWelcomePlace()) }

    /// Whether the welcome waits on iCloud and offers no way past it yet.
    private var isCheckingCloud: Bool {
        isLanding && welcome.waitsOnCloud && !welcome.offersSetupWithoutCloud
    }

    private var welcomeOpener: ((SetupWalkChip) -> Void)? {
        guard !isCheckingCloud else { return nil }
        return openStep
    }

    /// Whether the welcome's buttons run the width of a phone.
    private var fillsWidth: Bool {
        standsAlone && horizontalSizeClass == .compact
    }

    /// The Space whose page is open now, which steps standing alone wear.
    private var openSpace: SetupDraftSpace? {
        setup.space(state.walk.editedSpaceID)
    }

    /// The look the steps wear: the open Space's, when they stand alone.
    private var wornLook: SpaceBranding? {
        standsAlone ? openSpace?.customization.branding : nil
    }

    // MARK: - Actions - Drawing

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isLanding {
                landing
                    .transition(.opacity)
            } else {
                steps
                    .transition(.opacity)
            }
        }
        .browserSetupPaperContent(wearing: wornLook, over: colorScheme)
        .background {
            if standsAlone { background }
        }
        .tint(CrestBrandTheme.accent)
        .disabled(isFinishing)
        // Handing over, steps standing alone slide away down the screen.
        .visualEffect { [isTakingOver] content, geometry in
            content.offset(y: isTakingOver ? geometry.size.height : 0)
        }
        .sheet(item: $previewedSpace) { space in
            MobileSetupPreviewSheet(browser: browser, setup: setup, spaceID: space.id)
        }
    }

    /// Crest's paper, or, on a Space's page, the Space's own look.
    private var background: some View {
        ZStack {
            BrowserSetupPaper()
            if let wornLook {
                BrowserSpaceBannerBackground(look: wornLook.painted)
                    .transition(.opacity)
            }
        }
        .animation(CrestMotion.onboardingStep, value: openSpace?.spaceID)
        .ignoresSafeArea()
    }

    /// The welcome: the steps ahead, a greeting, and the way in, filling the
    /// screen as Crest's website opens on a Mac or an iPad, and stacked to
    /// the phone's width on a phone.
    @ViewBuilder
    private var landing: some View {
        if fillsWidth {
            MobileSetupPhoneLanding(
                walk: state.walk, welcome: welcome, errorMessage: errorMessage, open: welcomeOpener
            ) {
                continueButton
            } other: {
                otherWayIn
            }
        } else {
            // At the largest text sizes the welcome can outgrow the screen,
            // so it scrolls rather than hide the way in.
            GeometryReader { geometry in
                ScrollView {
                    BrowserSetupLanding(walk: state.walk, welcome: welcome, open: welcomeOpener) {
                        otherWayIn
                    } forward: {
                        continueButton
                    }
                    .overlay(alignment: .bottom) {
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.callout)
                                .foregroundStyle(CrestColor.danger)
                                .multilineTextAlignment(.center)
                                .padding(MobileSetupStepsMetrics.footerInset)
                        }
                    }
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    /// The way in.
    private var continueButton: some View {
        let offered = state.walk.forward
        return Button {
            guard !isCheckingCloud else { return }
            leaveCloudWait()
            press(offered)
        } label: {
            HStack(spacing: CrestSpacing.small) {
                if isCheckingCloud { ProgressView() }
                Text(offered.button.title)
            }
            .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .buttonStyle(.crestPrimary)
        .disabled(isCheckingCloud || !offered.isEnabled)
        .accessibilityIdentifier(offered.button.accessibilityIdentifier)
    }

    /// What the welcome offers beside the way in: Cancel when setup was
    /// opened for one step, or Crest as iCloud brought it.
    @ViewBuilder
    private var otherWayIn: some View {
        if let leading = state.walk.leading {
            Button {
                press(leading)
            } label: {
                Text(leading.button.title).frame(maxWidth: fillsWidth ? .infinity : nil)
            }
            .buttonStyle(.crestSecondary)
            .disabled(!leading.isEnabled)
            .accessibilityIdentifier(leading.button.accessibilityIdentifier)
        } else if welcome.opensCrest {
            Button(action: openCrest) {
                Text("Start Browsing").frame(maxWidth: fillsWidth ? .infinity : nil)
            }
            .buttonStyle(.crestSecondary)
            .accessibilityIdentifier(BrowserSetupAccessibilityID.openCrest)
        }
    }

    /// The step open now, its page, and the way on. The page runs the
    /// whole height, to the bottom of the screen, and the chips and the
    /// buttons float over it: the page fades out under the chips and scrolls
    /// on under the buttons.
    private var steps: some View {
        GeometryReader { geometry in
            stepsLayers(bottomInset: geometry.safeAreaInsets.bottom)
        }
    }

    /// The page under the chips and the buttons, its end clear of the
    /// buttons and of `bottomInset`, the screen's own room at the bottom.
    private func stepsLayers(bottomInset: CGFloat) -> some View {
        let pages = MobileSetupPages(
            setup: setup, preview: { preview }, standsAlone: standsAlone, shownSpaceID: $shownSpaceID,
            openSpace: openSpacePage, previewSpace: previewSpace, prepareCrest: prepareCrest)
        return ZStack {
            BrowserSetupPageStack(place: state.place, cameBack: state.cameBack) { place in
                place?.drawn(by: pages)
            }
            .contentMargins(.top, MobileSetupStepsMetrics.headerBand, for: .scrollContent)
            .contentMargins(.bottom, MobileSetupStepsMetrics.footerBand + bottomInset, for: .scrollContent)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: MobileSetupStepsMetrics.headerBand)
                    Color.black
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            VStack(spacing: 0) {
                BrowserSetupStepChips(chips: state.walk.chips, size: .compact, open: openStep)
                    .padding(.horizontal, MobileSetupStepsMetrics.headerInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: MobileSetupStepsMetrics.headerHeight)
                    .padding(.top, MobileSetupStepsMetrics.headerTop)
                Spacer(minLength: 0)
                footer
            }
        }
    }

    /// Back on the leading side, to the page before; the way on, on the
    /// trailing side; both floating over the page.
    private var footer: some View {
        VStack(spacing: CrestSpacing.small) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(CrestColor.danger)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: CrestSpacing.small) {
                // Frosted glass under the quiet pill, so the page scrolling
                // behind it doesn't show through its title.
                if let leading = state.walk.leading {
                    BrowserSetupWalkButton(offered: leading) { press(leading) }
                        .buttonStyle(.crestSecondary)
                        .glassEffect(.regular, in: .capsule)
                }
                Spacer(minLength: 0)
                if isFinishing { ProgressView() }
                forward
                    .buttonStyle(.crestPrimary)
            }
        }
        .padding(MobileSetupStepsMetrics.footerInset)
    }

    private var forward: some View {
        let offered = state.walk.forward
        return BrowserSetupWalkButton(offered: offered) { press(offered) }
    }

    // MARK: - Actions - Walking

    private func press(_ offered: SetupOfferedButton) {
        guard offered.isEnabled, !isFinishing else { return }
        offered.move.perform(on: self)
    }

    private func openStep(_ chip: SetupWalkChip) {
        guard !isCheckingCloud, chip.open.place != state.place else { return }
        leaveCloudWait()
        show(chip.open)
    }

    private func openSpacePage(_ spaceID: UUID) {
        show(ShowSetupPlace(place: .setupSpacePlace(SetupSpacePlace(spaceID: spaceID))))
        if let editedSpaceID = browser.core.state.setupFlow?.walk.editedSpaceID {
            shownSpaceID = editedSpaceID
        }
    }

    private func leaveCloudWait() {
        if isLanding && welcome.waitsOnCloud { setUpWithoutCloud() }
    }

    private func show(_ intent: ShowSetupPlace) {
        _ = try? browser.core.send(intent)
    }

    private func previewSpace(_ spaceID: UUID) {
        previewedSpace = BrowserSetupPreviewedSpace(id: spaceID)
    }
}

extension MobileSetupSteps: SetupMovePerformer {
    // MARK: - Actions - Performing moves

    func setupGoMove(_ value: SetupGoMove) {
        show(value.show)
    }

    func setupFinishMove(_ value: SetupFinishMove) {
        startBrowsing()
    }

    func setupLeaveMove(_ value: SetupLeaveMove) {
        close()
    }
}

/// The Space Preview shows.
struct BrowserSetupPreviewedSpace: Identifiable {
    let id: UUID
}

enum MobileSetupStepsMetrics {
    static let headerHeight: CGFloat = 40
    static let headerTop: CGFloat = 12
    static let headerInset: CGFloat = 20
    /// The height of the chips' band, which the page starts below and fades
    /// out under.
    static let headerBand: CGFloat = 60
    static let footerInset = EdgeInsets(top: 12, leading: 20, bottom: 12, trailing: 20)
    /// The room the page leaves after its end, so it scrolls clear of the
    /// buttons floating over it.
    static let footerBand: CGFloat = 76
    /// How long the last step waits, once it opens, to bring Crest up
    /// behind setup: past the slide that opens it.
    static let prepareDelay = Duration.milliseconds(800)
}
