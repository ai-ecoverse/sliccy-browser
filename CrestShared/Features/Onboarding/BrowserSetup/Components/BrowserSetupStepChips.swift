import SwiftUI

/// The walk's steps as chips of colored paper, numbered, each in its step's
/// brand color and set at a slight angle, as Crest's website names its
/// sections. On the welcome every chip shows whole, as what setup will do.
/// Once the walk starts, the chip of the step open now names it and lifts,
/// the steps done keep their color, and the steps ahead wait as plain paper,
/// so the row reads as how far the walk has come. Where the steps can be
/// opened, each chip opens its step.
struct BrowserSetupStepChips: View {
    // MARK: - Types

    /// How large the chips are, and whether every chip names its step.
    struct Size {
        /// Every chip whole and large, as the welcome shows them.
        static let welcome = Size(
            height: 46, title: 16, number: 12, radius: 16, padding: 18, gap: 10, namesEvery: true)
        /// Small chips over the steps, only the step open now named.
        static let compact = Size(
            height: 30, title: 13, number: 11, radius: 10, padding: 11, gap: 6, namesEvery: false)

        let height: CGFloat
        let title: CGFloat
        let number: CGFloat
        let radius: CGFloat
        let padding: CGFloat
        let gap: CGFloat
        /// Whether every chip names its step, rather than only the one open.
        let namesEvery: Bool
    }

    // MARK: - Variables

    let chips: [SetupWalkChip]
    let size: Size
    /// Opens the place named by a chip, where the chips can be pressed.
    var open: ((SetupWalkChip) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.liesOnBrowserSetupPaper) private var liesOnPaper

    // MARK: - Actions - Drawing

    var body: some View {
        if let open {
            row { index, chip in
                Button {
                    open(chip)
                } label: {
                    tile(chip, at: index)
                }
                .buttonStyle(BrowserSetupStepChipButtonStyle())
                .accessibilityLabel(Text(chip.step.title))
                .accessibilityAddTraits(chip.isOpen ? .isSelected : [])
                .accessibilityIdentifier("setup-step-\(chip.step.name)")
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(SetupLabel.steps.text))
        } else {
            row { index, chip in tile(chip, at: index) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Setup progress"))
                .accessibilityValue(chips.first(where: \.isOpen).map { Text($0.step.title) } ?? Text("Welcome"))
        }
    }

    /// The chips in a row, each as `content` draws it, set at its angle.
    private func row<Chip: View>(@ViewBuilder _ content: @escaping (Int, SetupWalkChip) -> Chip) -> some View {
        CrestFlowLayout(gap: size.gap, alignment: .center) {
            ForEach(Array(chips.enumerated()), id: \.element.step) { index, chip in
                content(index, chip)
                    .rotationEffect(.degrees(BrowserSetupStepChipsMetrics.tilt(at: index)))
            }
        }
        .animation(
            CrestMotion.setupChips.unlessReducingMotion(reduceMotion),
            value: chips.firstIndex(where: \.isOpen))
    }

    /// A step's chip: its number, and its name where the chip names it, on
    /// its color once the walk has reached it, or on paper while it waits.
    private func tile(_ chip: SetupWalkChip, at index: Int) -> some View {
        let step = chip.step
        let isOpen = chip.isOpen
        let isColored = size.namesEvery || chip.isReached
        let shape = RoundedRectangle(cornerRadius: size.radius, style: .continuous)
        return HStack(spacing: CrestSpacing.small) {
            Text(verbatim: String(format: "%02d", index + 1))
                .font(CrestTypography.display(size.number))
                .fixedSize()
                .opacity(BrowserSetupStepChipsMetrics.numberOpacity)
            if size.namesEvery || isOpen {
                Text(step.title)
                    .font(CrestTypography.display(size.title))
                    .lineLimit(1)
                    .fixedSize()
                    .transition(.opacity.combined(with: .scale(scale: CrestMotion.entranceScale, anchor: .leading)))
            }
        }
        .foregroundStyle(isColored ? AnyShapeStyle(CrestBrandPalette.ink) : AnyShapeStyle(.secondary))
        .padding(.horizontal, size.padding)
        .frame(height: size.height)
        .background {
            if isColored {
                shape.fill(step.visit(with: BrowserSetupStepColors()))
            } else {
                shape.fill(liesOnPaper ? BrowserSetupPaper.raisedFill : CrestBrandTheme.surface)
                    .overlay {
                        shape.strokeBorder(
                            liesOnPaper ? BrowserSetupPaper.raisedEdge : CrestBrandTheme.line,
                            lineWidth: CrestLayout.hairline)
                    }
            }
        }
        .crestElevation(isOpen ? .lifted : .control)
        .scaleEffect(isOpen && !size.namesEvery ? BrowserSetupStepChipsMetrics.liftedScale : 1)
        .zIndex(isOpen ? 1 : 0)
    }
}

enum BrowserSetupStepChipsMetrics {
    /// The angles the chips sit at, in turn, as if laid down by hand.
    static let tilts: [Double] = [-2, 1.5, -1, 2]
    static let numberOpacity = 0.7
    static let liftedScale: CGFloat = 1.06
    static let pressedScale: CGFloat = 0.95
    static let hoveredScale: CGFloat = 1.04

    static func tilt(at index: Int) -> Double {
        tilts[index % tilts.count]
    }
}

/// A chip that opens its step: it sinks a little while pressed and, under a
/// pointer, rises a little.
private struct BrowserSetupStepChipButtonStyle: ButtonStyle {
    // MARK: - Actions - Drawing

    func makeBody(configuration: Configuration) -> some View {
        BrowserSetupStepChipButton(configuration: configuration)
    }
}

private struct BrowserSetupStepChipButton: View {
    // MARK: - Variables

    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale: CGFloat {
        configuration.isPressed
            ? BrowserSetupStepChipsMetrics.pressedScale : isHovered ? BrowserSetupStepChipsMetrics.hoveredScale : 1
    }

    // MARK: - Actions - Drawing

    var body: some View {
        configuration.label
            .scaleEffect(scale)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .animation(CrestMotion.setupChipFeedback.unlessReducingMotion(reduceMotion), value: scale)
    }
}
