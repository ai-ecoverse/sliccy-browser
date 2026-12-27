import SwiftUI

/// The Space's header while its rows are picked: the Space's crest beside how
/// much is picked, then All and Done where the title's menu was.
struct BrowserSpaceHeaderPickingRow: View {
    // MARK: - Variables

    let space: BrowserSpaceIdentity
    let picking: BrowserSpaceHeaderPicking
    let iconSize: CGFloat
    let titleSpacing: CGFloat
    let titleFont: Font

    // MARK: - Actions - Drawing

    var body: some View {
        let allArePicked = picking.allArePicked()
        let picks = picking.picks()
        HStack(spacing: titleSpacing) {
            BrowserSpaceIdentityIcon(identity: space, size: iconSize)
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                Text(verbatim: picks?.title ?? "")
                Text(picks?.count ?? 0, format: .number)
            }
            .font(titleFont)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .contentTransition(.numericText())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: picks?.title ?? ""))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("picked-count")

            Spacer(minLength: 0)

            Button(action: picking.toggleAll) {
                Text(allArePicked ? "None" : "All")
                    .font(CrestTypography.buttonTitle)
                    .padding(.horizontal, CrestSpacing.small)
                    .frame(minHeight: CrestLayout.touchHitTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel(allArePicked ? "Deselect All" : "Select All")
            .accessibilityIdentifier("pick-all-tabs")

            Button("Done", action: picking.done)
                .buttonStyle(CrestButtonStyle(role: .primary, tint: .primary))
                .fixedSize()
                .accessibilityIdentifier("finish-picking")
        }
    }
}

#if DEBUG
    #Preview("Picking") {
        BrowserSpaceHeaderPickingRow(
            space: BrowserSpaceBrandingPreviewFixture.simpleSpace.identity,
            picking: BrowserSpaceHeaderPicking(
                picks: { SelectionBarAnswer(title: "3 tabs selected", count: 3, rows: []) },
                allArePicked: { false }, toggleAll: {}, done: {}),
            iconSize: 22, titleSpacing: CrestSpacing.small, titleFont: .callout.weight(.semibold)
        )
        .padding().frame(width: 320)
    }
#endif
