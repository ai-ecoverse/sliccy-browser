import SwiftUI

/// A glyph button that floats over a page on glass of its own.
struct MobileCompactIconButton: View {
    // MARK: - Variables

    let title: String
    let systemImage: String
    var enabled = true
    let action: () -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
        }
        .buttonStyle(CrestGlassButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

#if DEBUG
    #Preview("Enabled and disabled") {
        HStack {
            MobileCompactIconButton(title: "New Tab", systemImage: "plus", action: {})
            MobileCompactIconButton(title: "Back", systemImage: "chevron.left", enabled: false, action: {})
        }.padding()
    }
#endif
