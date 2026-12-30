import SwiftUI

/// The single row inside the address field: leading glyph or site control, the
/// address itself, the clear control, the trailing site control, and the
/// buttons the layout puts in the field.
struct BrowserSidebarAddressFieldContent<
    LeadingAccessory: View,
    TrailingAccessory: View,
    HeldButton: View
>: View {
    let configuration: BrowserSidebarAddressFieldConfiguration
    private let leadingAccessory: LeadingAccessory
    private let trailingAccessory: TrailingAccessory
    /// How each button the field holds draws.
    private let heldButton: (BrowserAddressHeldButtons.Button) -> HeldButton

    @Environment(\.browserAddressEdit) private var edit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Namespace private var row
    @State private var trailingSpace: CGFloat = 0

    init(
        configuration: BrowserSidebarAddressFieldConfiguration,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory,
        @ViewBuilder trailingAccessory: () -> TrailingAccessory,
        @ViewBuilder heldButton: @escaping (BrowserAddressHeldButtons.Button) -> HeldButton
    ) {
        self.configuration = configuration
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
        self.heldButton = heldButton
    }

    var body: some View {
        // The field stays put as it shows another Space: the address and
        // the site's controls pop out and the new Space's pop in, unless
        // both Spaces show only the prompt.
        let held = configuration.heldButtons
        // AppKit paints past the field's alignment rect. Keep the gap
        // before the hidden controls so the visible text clears the curve.
        let extensionWidth = edit?.model == nil ? 0 : max(0, trailingSpace - configuration.metrics.contentSpacing)
        HStack(spacing: configuration.metrics.contentSpacing) {
            if !held.leadingKept.isEmpty {
                heldRow(held.leadingKept)
            }

            if configuration.showsLeadingAccessory || configuration.showsPlaceholderGlyph {
                BrowserAddressSwap(swapID: configuration.swapID) { leadingControl }
            }

            // The address starts with what a person reads first, the site,
            // so it moves over for the buttons here rather than going under
            // them.
            if !held.leadingFloating.isEmpty {
                heldRow(held.leadingFloating)
                    .transition(.opacity)
            }

            BrowserAddressContent(
                text: configuration.text,
                isEditing: configuration.isEditing,
                displayAddress: configuration.displayAddress,
                focusRequest: configuration.focusRequest,
                activate: configuration.activate,
                editorAccessibilityLabel: configuration
                    .addressAccessibilityLabel,
                editorAccessibilityIdentifier: configuration
                    .addressAccessibilityIdentifier,
                summaryAccessibilityIdentifier: configuration
                    .addressDisplayAccessibilityIdentifier,
                prompt: configuration.prompt,
                promptSymbol: configuration.promptSymbol,
                swapID: configuration.swapID,
                display: BrowserDeviceAppearanceStore.shared.address.display,
                editorExtension: extensionWidth,
                submit: configuration.submit
            )
            .modifier(
                BrowserSidebarTrailingControlClearance(
                    width: BrowserAddressHeldButtons.width(
                        of: held.trailingFloating, spacing: configuration.metrics.accessorySpacing),
                    isActive: edit?.model == nil && !held.trailingFloating.isEmpty)
            )
            // Keep the controls in the layout for the resting summary, but
            // give the editor their space while they are hidden.
            .padding(.trailing, -extensionWidth)
            .onGeometryChange(for: CGFloat.self) { [row, measures = edit != nil] proxy in
                guard measures, let bounds = proxy.bounds(of: .named(row)) else { return 0 }
                return max(0, bounds.maxX - proxy.size.width)
            } action: {
                trailingSpace = $0
            }
            .overlay(alignment: .trailing) {
                if !held.trailingFloating.isEmpty {
                    trailing(heldRow(held.trailingFloating))
                        .transition(.opacity)
                }
            }

            if configuration.showsClearControl {
                BrowserSidebarAddressClearButton(
                    text: configuration.text,
                    font: configuration.metrics.clearControlFont
                )
            }

            if configuration.showsTrailingAccessory {
                // A row of its own: the swap stacks what it holds in one
                // place, which would draw two controls over each other.
                BrowserAddressSwap(swapID: configuration.swapID) {
                    trailing(HStack(spacing: configuration.metrics.accessorySpacing) { trailingAccessory })
                }
            }

            if !held.trailingKept.isEmpty {
                trailing(heldRow(held.trailingKept))
            }
        }
        .coordinateSpace(name: row)
        // The site's controls can follow the Space a moment later, once its
        // page is ready. They pop with the address's timing, and it moves
        // aside for them as smoothly.
        .animation(siteControlsAnimation, value: configuration.hasActiveSite)
        .animation(CrestMotion.addressSwap.unlessReducingMotion(reduceMotion), value: configuration.swapID)
    }

    /// The site's controls popping in as the address does, or out as the
    /// old address does.
    private var siteControlsAnimation: Animation? {
        let animation = configuration.hasActiveSite ? CrestMotion.addressSwapIn : CrestMotion.addressSwapOut
        return animation.unlessReducingMotion(reduceMotion)
    }

    private func trailing(_ controls: some View) -> some View {
        let editing = edit?.model != nil
        return
            controls
            .opacity(editing ? 0 : 1)
            .allowsHitTesting(!editing)
            .accessibilityHidden(editing)
            .animation(edit?.surfaceAnimation(reduceMotion: reduceMotion), value: editing)
    }

    private func heldRow(_ buttons: [BrowserAddressHeldButtons.Button]) -> some View {
        HStack(spacing: configuration.metrics.accessorySpacing) {
            ForEach(buttons) { heldButton($0) }
        }
    }

    @ViewBuilder
    private var leadingControl: some View {
        if configuration.showsLeadingAccessory {
            leadingAccessory
        } else if configuration.showsPlaceholderGlyph {
            BrowserSidebarAddressPlaceholderGlyph(
                isSecure: configuration.isSecure,
                metrics: configuration.metrics
            )
        }
    }
}
