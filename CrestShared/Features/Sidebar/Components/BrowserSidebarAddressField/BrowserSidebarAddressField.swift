import SwiftUI

/// The sidebar's address field, on every shell.
///
/// The field owns the address, the editing ring, the loading wash, and the
/// matched-geometry anchors that turn it into the command palette and the
/// utility search toolbar. What it does not own are the two controls a live
/// site contributes: those reach into a page layer that is the platform's own,
/// so they arrive as slots the field decides *when* to draw rather than views
/// it knows how to build, as do the buttons a layout puts in the field. A
/// long press keeps the text field's own menu.
struct BrowserSidebarAddressField<LeadingAccessory: View, TrailingAccessory: View, HeldButton: View>: View {
    // MARK: - Variables

    private let configuration: BrowserSidebarAddressFieldConfiguration
    private let leadingAccessory: LeadingAccessory
    private let trailingAccessory: TrailingAccessory
    /// How each button the configuration's `heldButtons` names draws.
    private let heldButton: (BrowserAddressHeldButtons.Button) -> HeldButton

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var handoffAnimation: Animation? {
        configuration.commandPaletteHandoff.fieldAnimation.unlessReducingMotion(reduceMotion)
    }

    // MARK: - Initializers

    init(
        configuration: BrowserSidebarAddressFieldConfiguration,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory = { EmptyView() },
        @ViewBuilder trailingAccessory: () -> TrailingAccessory = {
            EmptyView()
        },
        @ViewBuilder heldButton: @escaping (BrowserAddressHeldButtons.Button) -> HeldButton = { _ in EmptyView() }
    ) {
        self.configuration = configuration
        self.leadingAccessory = leadingAccessory()
        self.trailingAccessory = trailingAccessory()
        self.heldButton = heldButton
    }

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserSidebarAddressFieldContent(configuration: configuration) {
            leadingAccessory
        } trailingAccessory: {
            trailingAccessory
        } heldButton: {
            heldButton($0)
        }
        .browserAddressFieldSurface(
            metrics: configuration.metrics,
            progress: configuration.progress,
            progressProvider: configuration.progressProvider,
            isLoading: configuration.isLoading,
            isEditing: configuration.isEditing.wrappedValue,
            ownAccent: configuration.ownAccent,
            activate: configuration.surfaceActivation
        )
        .animation(handoffAnimation) {
            $0.opacity(configuration.commandPaletteHandoff.fieldOpacity)
        }
    }
}
