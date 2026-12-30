import SwiftUI

/// The Space manager's own settings, in a flyout from its bar: how fast its
/// cards slide in.
struct BrowserSpaceManagerOptionsButton: View {
    // MARK: - Variables

    @State private var isPresented = false

    var body: some View {
        Button("Space Manager Options", systemImage: "slider.horizontal.3") { isPresented = true }
            .labelStyle(.iconOnly)
            .buttonStyle(CrestChromeButtonStyle())
            .help("Space Manager Options")
            .accessibilityIdentifier("space-manager-options")
            .crestPopover(isPresented: $isPresented, arrowEdge: .bottom) {
                BrowserSpaceManagerOptions()
            }
    }
}

/// How fast the Space manager comes and goes, its cards' slide and the
/// window's crossfade into it alike: from at once to their full length.
private struct BrowserSpaceManagerOptions: View {
    // MARK: - Static Variables

    private static let width: CGFloat = 280

    // MARK: - Variables

    private let appearance = BrowserDeviceAppearanceStore.shared

    var body: some View {
        let number = AppearanceNumber.spaceManagerOpenLength
        VStack(alignment: .leading, spacing: CrestSpacing.small) {
            Text("Animation")
                .font(.headline)
            Slider(
                value: appearance.binding(appearance.spaceManagerOpenLength) {
                    SetAppearanceNumber(number: number, value: $0)
                },
                in: number.minimum...number.maximum, step: number.step ?? 0.05
            ) {
                Text("Animation")
            } minimumValueLabel: {
                Text("Instant")
            } maximumValueLabel: {
                Text("Normal")
            }
            .labelsHidden()
            .accessibilityIdentifier("space-manager-animation")
        }
        .padding(CrestSpacing.medium)
        .frame(width: Self.width)
    }
}
