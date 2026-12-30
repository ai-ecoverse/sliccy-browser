import SwiftUI

/// One of a Library view's filters, as a capsule in the Space picker's well.
/// Pressing its title edits the filter, and the round control in its
/// trailing curve removes it. The two never light together: while the
/// pointer rests on the title the whole capsule takes the design system's
/// hover, and while it rests on the remove control only that control's
/// circle does, concentric with the capsule's end.
struct BrowserLibraryFilterChip: View {
    // MARK: - Variables

    let chip: LibraryChip
    let height: CGFloat
    /// The widest the capsule may be, past which its title is cut in the
    /// middle, where a host or a phrase differs least.
    let maxWidth: CGFloat
    let edit: () -> Void
    let remove: () -> Void

    @State private var isOverTitle = false
    @State private var isOverRemove = false
    @Environment(\.colorScheme) private var colorScheme

    /// How far the remove control's circle stands in from the capsule.
    private var inset: CGFloat { CrestSpacing.extraSmall }

    var body: some View {
        Button(action: edit) {
            Label {
                Text(verbatim: chip.title)
            } icon: {
                Image(systemName: chip.field.symbol)
                    .foregroundStyle(.secondary)
            }
            .labelStyle(BrowserLibraryFilterChipLabelStyle())
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.leading, CrestSpacing.small + CrestSpacing.extraExtraSmall)
            // The square at the capsule's end belongs to the remove control.
            .padding(.trailing, height)
            .frame(height: height)
            .frame(maxWidth: maxWidth, alignment: .leading)
        }
        .buttonStyle(BrowserLibraryFilterChipStyle(isHovering: isOverTitle && !isOverRemove, height: height))
        .onHover { isOverTitle = $0 }
        .help(chip.title)
        .accessibilityHint("Edit Filter")
        .overlay(alignment: .trailing) {
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: height * 0.36, weight: .semibold))
            }
            .buttonStyle(CrestChromeButtonStyle.circle(diameter: height - 2 * inset, hitOutset: inset))
            .onHover { isOverRemove = $0 }
            .help("Remove Filter")
            .accessibilityLabel("Remove \(chip.title)")
        }
        .background(CrestSpaceIconPickerTone.over(colorScheme).wellColor, in: Capsule())
    }
}

/// The chip's title press: the design system's surface over the whole
/// capsule, lit by the hover the chip reports rather than its own, so the
/// remove control can keep the pointer to itself.
private struct BrowserLibraryFilterChipStyle: ButtonStyle {
    let isHovering: Bool
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Capsule())
            .crestInteractiveSurface(
                isSelected: false, isHovering: isHovering, cornerRadius: height / 2,
                isPressed: configuration.isPressed)
    }
}

/// A chip's symbol close beside its title, smaller than the title, as a
/// tab's favicon sits beside its name.
private struct BrowserLibraryFilterChipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: CrestSpacing.extraSmall + 1) {
            configuration.icon
                .imageScale(.small)
            configuration.title
        }
    }
}
