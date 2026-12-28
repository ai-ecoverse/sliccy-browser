import SwiftUI

struct BrowserGettingStartedView: View {
    /// How many times the guide has come on screen in a browser window
    /// of this process, which setup's hand-off watches so it gives way
    /// only once the window it hands to shows the guide.
    private(set) static var presentations = 0

    @Bindable var state: BrowserGettingStartedState
    private var practice: BrowserGettingStartedPractice { state.practice }
    private var chapter: GuideChapter {
        get { state.chapter }
        nonmutating set { state.chapter = newValue }
    }
    private var lesson: GuideLesson {
        get { state.lesson }
        nonmutating set { state.lesson = newValue }
    }

    init(state: BrowserGettingStartedState = BrowserGettingStartedState()) {
        self.state = state
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the guide shows in a browser window of its own, rather than
    /// setup's preview of one.
    @Environment(\.browserRootStylesWindow) private var isInBrowserWindow

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    masthead
                    chapterPicker
                    practiceStage(wide: wide, height: max(560, min(680, geometry.size.height - 175)))
                    footer
                }
                .padding(geometry.size.width < 600 ? 20 : 30)
                .frame(maxWidth: 1240)
                .frame(maxWidth: .infinity)
            }
            .browserNativeScrollState(state.scroll)
            .contentMargins(.trailing, 8, for: .scrollContent)
            .background(CrestBrandTheme.canvas)
        }
        .environment(practice.sidebarInteraction)
        .onDisappear { practice.sidebarInteraction.cancel() }
        .onAppear {
            if isInBrowserWindow { Self.presentations += 1 }
        }
        .font(CrestTypography.supportingBody)
        .animation(CrestMotion.guideChapter.unlessReducingMotion(reduceMotion), value: chapter)
    }

    /// One window keeps its identity as its position and width change between
    /// chapters. The sidebar can overhang in the tabs lesson; Split View brings
    /// the entire window back into the available canvas.
    private func practiceStage(wide: Bool, height: CGFloat) -> some View {
        GeometryReader { stage in
            let instructionsWidth: CGFloat = wide ? 280 : 220
            let windowX: CGFloat = chapter.showsLessons && wide ? instructionsWidth + 28 : 0
            let windowY: CGFloat = chapter.showsLessons && !wide ? 310 : 0
            ZStack(alignment: .topLeading) {
                if chapter.showsLessons {
                    VStack(alignment: .leading, spacing: 24) {
                        heading
                        tabLesson
                    }
                    .frame(width: wide ? instructionsWidth : stage.size.width, alignment: .leading)
                    .frame(height: wide ? height : 290, alignment: .center)
                    .transition(.opacity)
                }
                BrowserGettingStartedPracticeWindow(practice: practice, showsSplit: chapter.showsSplit)
                    .frame(
                        width: chapter.showsLessons && wide
                            ? max(760, stage.size.width - windowX) : stage.size.width,
                        height: height
                    )
                    .offset(x: windowX, y: windowY)
            }
            .animation(CrestMotion.guideStage.unlessReducingMotion(reduceMotion), value: chapter)
        }
        .frame(height: height + (chapter.showsLessons && !wide ? 310 : 0))
        .clipped()
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(chapter.title).font(CrestTypography.display(34))
            Text(chapter.introduction).font(CrestTypography.supportingBody).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var masthead: some View {
        HStack(spacing: 9) {
            CrestStartPageMark().frame(width: 24, height: 28)
            Text(GuideLabel.title.text).font(CrestTypography.label)
            Spacer()
            Button(GuideLabel.resetPractice.text, systemImage: "arrow.counterclockwise") {
                practice.reset()
                lesson = .pin
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
        }
    }

    private var chapterPicker: some View {
        HStack(spacing: 8) {
            ForEach(GuideChapter.all, id: \.self) { option in
                chapterButton(option)
            }
        }
    }

    private func chapterButton(_ option: GuideChapter) -> some View {
        CrestSelectableCard(
            isSelected: chapter == option, accessibilityLabel: Text(option.pickerTitle), density: .compact
        ) {
            selectChapter(option)
        } content: {
            HStack(spacing: 7) {
                Text(verbatim: String(format: "%02d", option.number)).font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(option.pickerTitle).font(CrestTypography.label)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, CrestSpacing.extraSmall)
        }
    }

    private var tabLesson: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(lesson.number) / \(GuideLesson.all.count)").font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(lesson.title).font(CrestTypography.display(25))
            Text(lesson.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack {
                    lessonActions
                    Spacer()
                    nextLesson
                }
                VStack(alignment: .leading, spacing: 12) {
                    lessonActions
                    nextLesson
                }
            }
        }

    }

    @ViewBuilder private var lessonActions: some View {
        if let hint = lesson.pointerHint {
            Text(hint).font(CrestTypography.note).foregroundStyle(.secondary)
        } else {
            HStack {
                ForEach(lesson.actions, id: \.self) { action in
                    BrowserGettingStartedActionButton(
                        practice: practice, action: action, title: action.title, symbol: action.symbol)
                }
            }
        }
    }

    private var nextLesson: some View {
        let next = GuideLesson.named(lesson.nextName)
        let label = next == nil ? GuideLabel.trySplitView : GuideLabel.next
        return Button(label.text, systemImage: "arrow.forward") {
            if let next {
                lesson = next
            } else if let chapter = lesson.nextChapter {
                selectChapter(chapter)
            }
        }.buttonStyle(.crestSecondary)
    }

    private func selectChapter(_ next: GuideChapter) {
        if next.showsSplit && chapter != next { practice.reset() }
        chapter = next
    }

    private var footer: some View {
        HStack {
            Text(GuideLabel.practiceIsolationNote.text).font(CrestTypography.note).foregroundStyle(.secondary)
            Spacer()
            if let next = GuideChapter.named(chapter.nextName) {
                Button(GuideLabel.nextChapter.text, systemImage: "arrow.forward") { selectChapter(next) }
                    .buttonStyle(.plain)
            } else {
                Text(GuideLabel.staysInSavedTabs.text).font(CrestTypography.note.weight(.semibold))
            }
        }
    }
}
