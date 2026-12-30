import SwiftUI

/// What a launch shows while its library is still opening, as when an update
/// moves a large one into new files.
struct BrowserLibraryPreparationView: View {
    var body: some View {
        VStack(spacing: CrestSpacing.large) {
            ProgressView()
            Text("Preparing your library…")
                .font(.headline)
        }
        .padding(CrestSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library-preparation")
    }
}
