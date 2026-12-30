import SwiftUI

struct BrowserPeekDestinationPrimaryButton: View {
    // MARK: - Types

    /// Offers its content at most `maximumWidth` and is as wide as the
    /// content answers, so a short title stays short and a long one is cut
    /// at the cap.
    private struct CappedWidth: Layout {
        let maximumWidth: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let content = subviews.first else { return .zero }
            let width = min(proposal.width ?? maximumWidth, maximumWidth)
            return content.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(
                at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
        }
    }

    /// Crest's press feedback, reporting each press as it starts and ends.
    private struct PressReportingStyle: ButtonStyle {
        let pressChanged: (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .crestPressFeedback(isPressed: configuration.isPressed, isEnabled: true)
                .onChange(of: configuration.isPressed) { _, isPressed in pressChanged(isPressed) }
        }
    }

    // MARK: - Static Variables

    private static let contentSpacing = CrestSpacing.small
    private static let title = "Open In…"
    private static let keys = BrowserShortcut(key: .character("o"), modifiers: .command)
    /// Lets the held title shrink a little rather than cut off on an iPhone's narrow bar.
    private static let heldTitleMinimumScale: CGFloat = 0.8

    // MARK: - Variables

    let selectedSpace: BrowserSpaceIdentity?
    var style = BrowserPeekControlStyle.actionBar
    let openInSelectedSpace: () -> Void
    /// What letting go of a held Open In does; no hold without one.
    var openInSelectedSpaceInBackground: (() -> Void)? = nil
    /// Also turns on middle click, which opens the page and lets the shell
    /// decide where, as it does for a modified click.
    var heldKeysOpenInBackground: (() -> Bool)? = nil

    @State private var isPressed = false
    /// Whether the press has been held long enough that letting go opens the
    /// page in the background.
    @State private var isHeldForBackground = false
    @State private var isPointerOver = false
    @State private var isModifierHeldForBackground = false

    @Environment(\.browserShortcuts) private var shortcuts

    /// Whether opening now, by letting go or by a click, keeps the page in
    /// the background.
    private var opensInBackground: Bool { isHeldForBackground || isModifierHeldForBackground }

    /// The keys, unless the person gave them to a command, which then has
    /// them here too.
    private var keys: BrowserShortcut? {
        shortcuts?.commands(assignedTo: Self.keys).isEmpty == false ? nil : Self.keys
    }

    private var help: LocalizedStringKey {
        let space = selectedSpace?.name ?? "Space"
        if opensInBackground { return "Open in \(space) in the background" }
        return keys == nil ? "Open in \(space)" : "Open in \(space) (⌘O)"
    }

    /// "Open in" and the Space's name where the style has room for it, cut
    /// short when the name is long, or else "Open In…". A held press or held
    /// keys that open in the background say so instead.
    @ViewBuilder private var title: some View {
        if opensInBackground {
            Text("Open in Background")
                .lineLimit(1)
                .minimumScaleFactor(Self.heldTitleMinimumScale)
        } else if let width = style.spaceNameWidth, let selectedSpace {
            CappedWidth(maximumWidth: width) {
                Text("Open in \(selectedSpace.name)")
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        } else {
            Text(Self.title)
                .lineLimit(1)
        }
    }

    var body: some View {
        readingModifiedClicks(armingBackgroundOpenOnHold(openButton))
            .keyboardShortcut(keys?.keyboardShortcut)
            .accessibilityLabel(Text(Self.title))
            .accessibilityValue(Text(selectedSpace?.name ?? "Space"))
            .accessibilityIdentifier("peek-open-selected-space")
            .help(help)
    }

    /// `button`, which a hold arms to open the page in the background where
    /// the shell offers that.
    // A shell that reads modifier keys opens in the background with a
    // modified click instead of a hold.
    @ViewBuilder private func armingBackgroundOpenOnHold(_ button: some View) -> some View {
        if openInSelectedSpaceInBackground != nil, heldKeysOpenInBackground == nil {
            button
                .buttonStyle(PressReportingStyle(pressChanged: pressChanged))
                .task(id: isPressed) { await armBackgroundAfterHold() }
                .sensoryFeedback(.impact(weight: .light), trigger: isHeldForBackground) { _, isHeld in isHeld }
        } else {
            button
        }
    }

    @ViewBuilder private func readingModifiedClicks(_ button: some View) -> some View {
        if heldKeysOpenInBackground != nil {
            button
                .modifier(BrowserPlatformRowAuxiliaryClickModifier(perform: openFromMiddleClick))
                .onHover { isPointerOver in
                    self.isPointerOver = isPointerOver
                    updateIsModifierHeldForBackground()
                }
                .onHeldKeysChange(updateIsModifierHeldForBackground)
                .accessibilityAction(named: Text("Open in Background"), openInBackgroundForAccessibility)
        } else {
            button
        }
    }

    // A method, not the stored closure: the middle-click seam takes a
    // `@MainActor @Sendable` action, which a stored closure can't convert to.
    private func openFromMiddleClick() {
        openInSelectedSpace()
    }

    // Keyboard, VoiceOver and Voice Control can't hold a modifier while clicking.
    private func openInBackgroundForAccessibility() {
        openInSelectedSpaceInBackground?()
    }

    private func updateIsModifierHeldForBackground() {
        isModifierHeldForBackground = isPointerOver && heldKeysOpenInBackground?() == true
    }

    private var openButton: some View {
        Button(action: openInSelectedSpaceOrBackground) {
            HStack(spacing: Self.contentSpacing) {
                if let selectedSpace {
                    BrowserSpaceIdentityIcon(
                        identity: selectedSpace,
                        size: style.iconSize,
                        takesTextColor: true
                    )
                } else {
                    Image(systemName: "square.grid.2x2")
                }
                title
            }
            .frame(maxWidth: style == .actionBar ? .infinity : nil)
            .padding(.leading, style.leadingInset)
            .padding(.trailing, style == .actionBar ? 0 : CrestSpacing.small)
            .frame(height: style.height)
            .contentShape(.rect)
        }
    }

    /// Letting go after a hold opens the page in the background; a tap, or
    /// ⌘O, opens it and shows it. The button calls this before its style
    /// reports the press ending, so a held press is still armed here.
    private func openInSelectedSpaceOrBackground() {
        if isHeldForBackground, let openInSelectedSpaceInBackground {
            openInSelectedSpaceInBackground()
        } else {
            openInSelectedSpace()
        }
    }

    /// A press that ends, by letting go or by sliding off the button,
    /// disarms the hold.
    private func pressChanged(_ isPressed: Bool) {
        self.isPressed = isPressed
        if !isPressed { isHeldForBackground = false }
    }

    private func armBackgroundAfterHold() async {
        guard isPressed else { return }
        try? await Task.sleep(for: .seconds(CrestMotion.longPressRecognitionDelay))
        guard !Task.isCancelled, isPressed else { return }
        isHeldForBackground = true
    }
}

extension View {
    /// Runs `action` whenever the modifier keys held change, where the
    /// platform reports them to a view. iPhone and iPad never report one.
    fileprivate func onHeldKeysChange(_ action: @escaping () -> Void) -> some View {
        #if os(macOS)
            onModifierKeysChanged(mask: .all, initial: false) { _, _ in action() }
        #else
            self
        #endif
    }
}

#if DEBUG
    #Preview("Component") {
        BrowserPeekDestinationPrimaryButton(
            selectedSpace: BrowserSpaceBrandingPreviewFixture.simpleSpace.identity, openInSelectedSpace: {}
        ).padding()
    }
#endif
