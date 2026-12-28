import SwiftUI

/// The keys of a shortcut, each in a box of its own, in the order a person
/// presses them: the order is the keyboard's, so it stays in a language that
/// reads from right to left. Assistive technology reads them as one thing,
/// and they dim with the control they belong to.
///
/// It shows nothing for a command without keys. The keys come from the core,
/// which knows how each platform writes them.
struct CrestKeyCaps: View {
    // MARK: - Variables

    let caps: [KeyCap]
    var size: CrestKeyCapSize = .regular

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.locale) private var locale

    // MARK: - Actions - Drawing

    var body: some View {
        if !caps.isEmpty {
            HStack(spacing: CrestSpacing.extraExtraSmall) {
                ForEach(caps.indices, id: \.self) { index in
                    box(caps[index])
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .fixedSize()
            .opacity(isEnabled ? 1 : CrestOpacity.disabledGlyph)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: caps.spokenDescription(locale: locale)))
        }
    }

    private func box(_ cap: KeyCap) -> some View {
        Text(verbatim: cap.displayString(locale: locale))
            .font(size.font)
            .foregroundStyle(.secondary)
            .padding(.horizontal, CrestSpacing.extraSmall)
            .frame(minWidth: size.side, minHeight: size.side)
            .background(CrestColor.chromeSurface, in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(CrestColor.subtleBorder, lineWidth: CrestLayout.hairline)
            }
    }

    private static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CGFloat(DesignLayout.keyCapRadius.points), style: .continuous)
    }
}

/// How large a key's box and what it says are.
struct CrestKeyCapSize {
    // MARK: - Static Variables

    /// Keys in a row of their own, such as a result's or a setting's.
    static let regular = CrestKeyCapSize(side: DesignLayout.keyCapSize, font: .caption.weight(.medium))
    /// Keys in a line of small text, such as a tooltip.
    static let compact = CrestKeyCapSize(side: DesignLayout.compactKeyCapSize, font: .caption2.weight(.medium))

    // MARK: - Variables

    /// The box's height and its least width.
    let side: CGFloat
    let font: Font

    // MARK: - Initializers

    private init(side: DesignLayout, font: Font) {
        self.side = CGFloat(side.points)
        self.font = font
    }
}

#if DEBUG
    #Preview("Keys") {
        let keys = [
            KeyCap(text: "⇧", name: .shift), KeyCap(text: "⌘", name: .command), KeyCap(text: "[", name: .leftBracket),
        ]
        VStack(spacing: CrestSpacing.medium) {
            CrestKeyCaps(caps: keys)
            CrestKeyCaps(caps: keys, size: .compact)
            CrestKeyCaps(caps: [KeyCap(text: "⌃", name: .control), KeyCap(text: nil, name: .pageDown)])
            CrestKeyCaps(caps: keys).disabled(true)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .padding()
    }
#endif
