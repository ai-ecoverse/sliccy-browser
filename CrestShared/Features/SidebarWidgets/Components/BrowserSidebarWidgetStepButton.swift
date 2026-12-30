import SwiftUI

/// The step an update waits on, as the primary button of a widget too small
/// for its whole card.
struct BrowserSidebarWidgetStepButton: View {
    // MARK: - Variables

    let card: SidebarWidgetCard
    let step: SidebarWidgetAction
    let source: BrowserSidebarWidgetSource

    // MARK: - Actions - Presentation

    var body: some View {
        Button {
            source.perform(step, on: card)
        } label: {
            Text(step.title)
        }
        .buttonStyle(.crestPrimary)
        .controlSize(.small)
        .fixedSize()
        .accessibilityLabel(Text(step.accessibilityLabel))
        .help(Text(step.help))
    }
}
