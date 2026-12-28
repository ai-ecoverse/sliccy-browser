import SwiftUI

/// A touch tour backed by the same isolated store and real sidebar as the Mac guide.
struct BrowserMobileGettingStartedView: View {
    /// The practice sidebar's corner, a step between the card and panel
    /// radii.
    private static let practiceSidebarCornerRadius: CGFloat = 20

    var showsCompactNavigation = false
    @Bindable var state: BrowserGettingStartedState
    private var practice: BrowserGettingStartedPractice { state.practice }
    private var lesson: GuideLesson {
        get { state.lesson }
        nonmutating set { state.lesson = newValue }
    }

    init(showsCompactNavigation: Bool = false, state: BrowserGettingStartedState = BrowserGettingStartedState()) {
        self.showsCompactNavigation = showsCompactNavigation
        self.state = state
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 700
            ScrollView {
                VStack(alignment: .leading, spacing: CrestSpacing.extraLarge) {
                    HStack(spacing: 10) {
                        CrestStartPageMark().frame(width: 24, height: 28)
                        Text(GuideLabel.title.text).font(.headline)
                        Spacer()
                        Button(GuideLabel.resetPractice.text, systemImage: "arrow.counterclockwise") {
                            practice.reset()
                            lesson = .pin
                        }
                        .labelStyle(.iconOnly)
                        .frame(width: CrestLayout.minimumHitTarget, height: CrestLayout.minimumHitTarget)
                    }
                    if wide {
                        HStack(alignment: .top, spacing: 28) {
                            tabLesson.frame(maxWidth: 300)
                            sidebar.frame(maxWidth: 380).frame(height: 510)
                        }
                    } else {
                        tabLesson
                        sidebar.frame(height: 470)
                    }
                    Text(GuideLabel.touchPracticeIsolationNote.text)
                        .font(.footnote).foregroundStyle(.secondary)
                    Text(GuideLabel.staysInSavedTabs.text)
                        .font(.footnote).foregroundStyle(.secondary)
                    HStack(alignment: .top, spacing: CrestSpacing.medium) {
                        Image(systemName: "hand.draw")
                            .font(.title2)
                            .foregroundStyle(CrestBrandPalette.coral)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Return to your tabs").font(.headline)
                            Text(
                                showsCompactNavigation
                                    ? "Swipe up on the URL bar or tap the tabs button on its right to return to your Space and start browsing."
                                    : "Select a tab in the sidebar, or choose New Tab to start browsing."
                            )
                            .font(.subheadline).foregroundStyle(.secondary)
                            Image(systemName: "square.on.square").font(.title3)
                        }
                    }
                    .padding(CrestSpacing.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CrestBrandTheme.surface, in: .rect(cornerRadius: CrestRadius.card))
                    .accessibilityIdentifier("getting-started-navigation-hint")
                }
                .padding(CrestSpacing.extraLarge)
                .frame(maxWidth: 980)
                .frame(maxWidth: .infinity)
                .id("mobile-guide-top")
            }
            .browserNativeScrollState(state.scroll)
            .background(CrestBrandTheme.canvas)
        }
        .environment(practice.sidebarInteraction)
        .onDisappear { practice.sidebarInteraction.cancel() }
        .animation(reduceMotion ? nil : CrestMotion.collection, value: practice.space.sidebar.lists.map(\.rows))

    }

    private var sidebar: some View {
        BrowserGettingStartedPracticeSidebar(
            practice: practice,
            capabilities: BrowserInteractionCapabilities(
                supportsHover: false, supportsTouch: true, pairsRowWithPromotedSurface: false,
                supportsMultiSelection: false)
        )
        .clipShape(.rect(cornerRadius: Self.practiceSidebarCornerRadius))
        .overlay(RoundedRectangle(cornerRadius: Self.practiceSidebarCornerRadius).strokeBorder(CrestBrandTheme.line))
        .accessibilityIdentifier("getting-started-practice-sidebar")
    }

    private var tabLesson: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.medium) {
            HStack {
                Text(GuideChapter.tabs.pickerTitle).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(lesson.number) / \(GuideLesson.all.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(lesson.touchTitle).font(CrestTypography.display(28))
            Text(lesson.touchDetail).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: CrestSpacing.medium) { lessonActions }
                VStack(alignment: .leading, spacing: CrestSpacing.medium) { lessonActions }
            }
            HStack {
                if let previous = GuideLesson.named(lesson.previousName) {
                    Button(GuideLabel.previous.text) { lesson = previous }
                        .frame(minHeight: CrestLayout.minimumHitTarget)
                }
                Spacer()
                let next = GuideLesson.named(lesson.nextName)
                let label = next == nil ? GuideLabel.practiceAgain : GuideLabel.next
                Button(label.text, systemImage: "arrow.forward") {
                    if let next {
                        lesson = next
                    } else {
                        practice.reset()
                        lesson = .pin
                    }
                }
                .frame(minHeight: CrestLayout.minimumHitTarget)
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private var lessonActions: some View {
        ForEach(lesson.touchActions, id: \.self) { action in
            BrowserGettingStartedActionButton(
                practice: practice, action: action, title: action.touchTitle, symbol: action.touchSymbol)
        }
    }

}
