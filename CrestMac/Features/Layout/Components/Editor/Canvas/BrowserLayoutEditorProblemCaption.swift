import SwiftUI

/// What the core says against landing the carried piece where it is held,
/// under the piece.
struct BrowserLayoutEditorProblemCaption: View {
    // MARK: - Variables

    let message: LocalizedStringResource?
    /// The environment SwiftUI gave the canvas.
    let environment: EnvironmentValues

    // MARK: - Actions - Presentation

    var body: some View {
        if let message {
            Text(message)
                .font(.caption)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background { CrestSurfaceLayer(shape: Capsule()) }
                .crestElevation(.control)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.self, environment)
        }
    }
}
