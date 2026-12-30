import SwiftUI

/// A shortcut's row: what it does, the keys it had while they are not its
/// default ones, the button that holds and takes its keys, and its menu. A
/// row of the system's keys has none of these, and shows a lock where no
/// command can take them.
///
/// Its controls keep their places whatever the row shows, and a question about
/// the keys is asked over the row, as tall as it. Where the page is narrow the
/// default keys go first, the row gives the arrow that puts them back no room
/// until it shows, and it grows for a title that takes more lines, so every
/// title can be read whole.
struct BrowserShortcutRowView: View, @MainActor Equatable {
    // MARK: - Variables

    let row: BrowserShortcutRow
    /// What the row waits for keys for, or nil while it does not.
    let recording: BrowserShortcutRecording?
    let question: BrowserShortcutQuestion?
    /// Whether the page is too narrow for the row's full width of keys.
    let isNarrow: Bool
    let model: BrowserShortcutSettingsModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { String(localized: row.title) }
    private var keysWidth: CGFloat {
        isNarrow ? BrowserShortcutSettingsMetrics.narrowKeysWidth : BrowserShortcutSettingsMetrics.keysWidth
    }
    private var resetTitle: String { SettingsLabel.resetNamedToDefault.text.filled(with: title) }

    // MARK: - Actions - Identity

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row && lhs.question?.id == rhs.question?.id && lhs.isNarrow == rhs.isNarrow
            && lhs.recording?.subject.title == rhs.recording?.subject.title
    }

    // MARK: - Actions - Drawing

    var body: some View {
        HStack(spacing: CrestSpacing.medium) {
            Image(systemName: row.symbol)
                .foregroundStyle(.secondary)
                .frame(width: BrowserShortcutSettingsMetrics.symbolWidth)
                .accessibilityHidden(true)
            ZStack {
                content
                    .opacity(question == nil ? 1 : 0)
                    .allowsHitTesting(question == nil)
                    .accessibilityHidden(question != nil)
                if let question {
                    BrowserShortcutQuestionView(title: title, question: question, model: model)
                        .transition(.opacity)
                }
            }
            .animation(CrestMotion.surface.unlessReducingMotion(reduceMotion), value: question?.id)
        }
        .padding(.horizontal, CrestSpacing.medium)
        .padding(.vertical, isNarrow ? CrestSpacing.extraSmall : 0)
        .frame(
            minHeight: BrowserShortcutSettingsMetrics.rowHeight,
            maxHeight: isNarrow ? nil : BrowserShortcutSettingsMetrics.rowHeight
        )
        .accessibilityElement(children: .contain)
    }

    private var content: some View {
        HStack(spacing: CrestSpacing.small) {
            if row.showsDefault {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: CrestSpacing.small) {
                        rowTitle
                        previousKeys
                    }
                    rowTitle
                }
            } else {
                rowTitle
            }
            if row.subject == nil {
                kept
            } else {
                if !isNarrow || row.isCustomized { resetButton }
                BrowserShortcutKeyButton(
                    row: row, title: title, width: keysWidth, recording: recording, model: model)
                moreButton
            }
        }
    }

    private var rowTitle: some View { BrowserShortcutRowTitle(row: row, isNarrow: isNarrow) }

    /// The system's keys, where another row has its button, and a lock on
    /// those no command can take.
    @ViewBuilder
    private var kept: some View {
        Group {
            if row.caps.isEmpty {
                Text(SettingsLabel.noKeys.text)
                    .foregroundStyle(.secondary)
            } else {
                CrestKeyCaps(caps: row.caps)
            }
        }
        .frame(width: keysWidth)
        Group {
            if row.isLocked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
                    .help(Text(SettingsLabel.systemKeepsKeys.text))
                    .accessibilityLabel(Text(SettingsLabel.systemKeepsKeys.text))
            } else {
                Color.clear
            }
        }
        .frame(width: CrestLayout.pointerHitTarget)
    }

    /// The default keys of a row that has others.
    private var previousKeys: some View {
        HStack(spacing: CrestSpacing.extraSmall) {
            Text(SettingsLabel.previousKeys.text)
            if row.defaultCaps.isEmpty {
                Text(SettingsLabel.noKeys.text)
            } else {
                CrestKeyCaps(caps: row.defaultCaps, size: .compact)
            }
        }
        .font(CrestTypography.metadata)
        .foregroundStyle(.secondary)
        .fixedSize()
    }

    /// The arrow that puts the default keys back, whose room stays while the
    /// row has nothing to put back, unless the page is narrow.
    private var resetButton: some View {
        Color.clear
            .frame(
                width: isNarrow
                    ? BrowserShortcutSettingsMetrics.resetDiameter : BrowserShortcutSettingsMetrics.resetTarget,
                height: BrowserShortcutSettingsMetrics.resetTarget
            )
            .overlay {
                if row.isCustomized {
                    Button {
                        model.reset(row)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(CrestTypography.badge)
                    }
                    .buttonStyle(
                        CrestChromeButtonStyle.circle(
                            diameter: BrowserShortcutSettingsMetrics.resetDiameter, showsRestingFill: true,
                            hitOutset: BrowserShortcutSettingsMetrics.resetOutset)
                    )
                    .accessibilityLabel(Text(verbatim: resetTitle))
                    .help(Text(verbatim: resetTitle))
                    .transition(.opacity)
                }
            }
            .animation(CrestMotion.surface.unlessReducingMotion(reduceMotion), value: row.isCustomized)
    }

    private var moreButton: some View {
        Button {
            BrowserShortcutRowMenu(row: row, model: model).present()
        } label: {
            Image(systemName: "ellipsis")
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: CGSize(width: CrestLayout.pointerHitTarget, height: CrestLayout.pointerHitTarget))
        )
        .help(Text(SettingsLabel.shortcutActions.text))
        .accessibilityLabel(Text(verbatim: SettingsLabel.shortcutActionsForCommand.text.filled(with: title)))
    }
}

/// What a row does, over why a search found it, what else does the same, or
/// who has its keys now.
private struct BrowserShortcutRowTitle: View {
    // MARK: - Variables

    let row: BrowserShortcutRow
    let isNarrow: Bool

    /// How many lines the title may take: as many as it needs in a row that
    /// grows for them, else two, or one over a second line.
    private var titleLines: Int? { isNarrow ? nil : hasSecondLine ? 1 : 2 }

    /// Whether a second line stands under the title.
    private var hasSecondLine: Bool { detail != nil || !row.alternates.isEmpty }

    private var detail: String? {
        if let word = row.foundBy { return SettingsLabel.foundByWord.text.filled(with: word) }
        if let command = row.takenBy { return SettingsLabel.usedBy.text.filled(with: command.title()) }
        return nil
    }

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(alignment: .leading, spacing: CrestFormRowMetrics.titleSpacing) {
            Text(row.title)
                .lineLimit(titleLines)
                .help(Text(row.title))
            if hasSecondLine {
                HStack(spacing: CrestSpacing.small) {
                    if let detail {
                        Text(verbatim: detail)
                            .lineLimit(1)
                    }
                    if !row.alternates.isEmpty { alternates }
                }
                .font(CrestTypography.metadata)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// As many of the other keys as there is room for, so they never widen
    /// the row.
    private var alternates: some View {
        ViewThatFits(in: .horizontal) {
            otherKeys(row.alternates)
            otherKeys(row.alternates.prefix(1))
            Color.clear
        }
        .frame(height: CrestKeyCapSize.compact.side)
    }

    /// `combinations` far enough apart to read as one each.
    private func otherKeys(_ combinations: some Collection<[KeyCap]>) -> some View {
        HStack(spacing: CrestSpacing.medium) {
            Text(SettingsLabel.otherKeys.text)
            ForEach(Array(combinations.enumerated()), id: \.offset) { _, caps in
                CrestKeyCaps(caps: caps, size: .compact)
            }
        }
    }
}

/// The one button that is a row's keys: pressing it waits for new ones in its
/// place.
private struct BrowserShortcutKeyButton: View {
    // MARK: - Variables

    let row: BrowserShortcutRow
    let title: String
    let width: CGFloat
    let recording: BrowserShortcutRecording?
    let model: BrowserShortcutSettingsModel

    private var isRecording: Bool { recording != nil }

    // MARK: - Actions - Drawing

    var body: some View {
        Button {
            model.toggleRecording(row)
        } label: {
            ZStack {
                keys
                    .opacity(isRecording ? 0 : 1)
                Text(prompt)
                    .minimumScaleFactor(BrowserShortcutSettingsMetrics.promptScale)
                    .padding(.horizontal, CrestSpacing.extraSmall)
                    .opacity(isRecording ? 1 : 0)
            }
            .font(CrestTypography.controlTitle)
            .lineLimit(1)
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: CGSize(width: width, height: BrowserShortcutSettingsMetrics.keysHeight),
                showsRestingFill: row.caps.isEmpty && !isRecording, isSelected: isRecording,
                tint: isRecording ? CrestBrandTheme.accentText : nil)
        )
        .background {
            if isRecording {
                BrowserShortcutKeyCatcher(
                    receive: model.record, clear: model.clearRecorded, end: endRecording, endsWhenPressedOutside: true
                )
                .onScrollVisibilityChange(threshold: BrowserShortcutSettingsMetrics.recordingVisibility) { isVisible in
                    if !isVisible { endRecording() }
                }
                .onDisappear(perform: endRecording)
            }
        }
        .help(Text(SettingsLabel.shortcutRecorderHelp.text))
        .accessibilityLabel(Text(verbatim: SettingsLabel.shortcutForCommand.text.filled(with: title)))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityHint(Text(SettingsLabel.shortcutRecorderHelp.text))
        .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.recorderPrefix + row.id)
    }

    /// Leaves the row's keys as they are: the person went elsewhere, or
    /// scrolled the row away.
    private func endRecording() { model.endRecording(in: row.id) }

    @ViewBuilder
    private var keys: some View {
        if !row.caps.isEmpty {
            CrestKeyCaps(caps: row.caps)
        } else if row.differs {
            Text(SettingsLabel.numbersDiffer.text)
        } else {
            Label(SettingsLabel.addKeys.text, systemImage: "plus")
        }
    }

    /// What the button waits for: the row's keys, or those of the one number
    /// the person is changing.
    private var prompt: String {
        guard let subject = recording?.subject else { return "" }
        let isWholeRow = subject.title == row.title
        return isWholeRow
            ? String(localized: subject.keysPrompt)
            : SettingsLabel.keysFor.text.filled(with: String(localized: subject.title))
    }

    private var spokenValue: String {
        if isRecording { return prompt }
        if !row.caps.isEmpty { return row.caps.spokenDescription() }
        return String(localized: (row.differs ? SettingsLabel.numbersDiffer : SettingsLabel.noShortcut).text)
    }
}

/// Asks, over a row, what the person wants to do about the keys they pressed.
private struct BrowserShortcutQuestionView: View {
    // MARK: - Variables

    let title: String
    let question: BrowserShortcutQuestion
    let model: BrowserShortcutSettingsModel

    // MARK: - Actions - Drawing

    var body: some View {
        HStack(spacing: CrestSpacing.small) {
            VStack(alignment: .leading, spacing: CrestFormRowMetrics.titleSpacing) {
                Text(verbatim: title)
                    .lineLimit(1)
                HStack(spacing: CrestSpacing.extraSmall) {
                    CrestKeyCaps(caps: question.caps, size: .compact)
                    Text(verbatim: question.message)
                        .font(CrestTypography.metadata)
                        .foregroundStyle(CrestColor.warning)
                        .lineLimit(1)
                        .help(Text(verbatim: question.message))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(BrowserShortcutSettingsAccessibilityID.question)

            Button(PromptLabel.cancel.text, role: .cancel, action: model.cancelQuestion)
                .keyboardShortcut(.cancelAction)
            Button(String(localized: question.answer.title), action: model.answerQuestion)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
