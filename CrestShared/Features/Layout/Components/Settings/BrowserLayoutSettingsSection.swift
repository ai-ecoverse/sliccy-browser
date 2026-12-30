import SwiftUI

/// A titled part of the editor's settings column: its name in caps, what it
/// reads now at its end, and its controls under it.
struct BrowserLayoutSettingsSection<Content: View>: View {
    // MARK: - Variables

    let title: LocalizedStringResource
    var readout: String? = nil
    @ViewBuilder let content: Content

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).crestCapsLabel()
                Spacer(minLength: CrestSpacing.small)
                if let readout {
                    Text(readout)
                        .fontWeight(.semibold)
                }
            }
            content
        }
    }
}
