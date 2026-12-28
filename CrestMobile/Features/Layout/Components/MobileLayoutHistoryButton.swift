import SwiftUI

/// Back or Forward: a tap walks the page's history and a hold lists it.
struct MobileLayoutHistoryButton: View {
    // MARK: - Variables

    let command: BrowserCommand?
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    private var direction: BrowserSidebarNavigationControl? {
        [BrowserSidebarNavigationControl.back, .forward].first { $0.command == command }
    }

    var body: some View {
        if let direction {
            let port = context.navigationPort
            switch form {
            case .column where !context.isArranging:
                MobileHistoryToolbarControl(
                    direction: direction, port: port, ending: MobileLayoutMenuEnding(context: context))
            case .column, .menu:
                step(direction, port)
            case .row, .bar, .rail, .line:
                step(direction, port)
                    .modifier(MobileLayoutButtonLook(form: form))
                    .commandHelp(direction.command)
                    .contextMenu { if !context.isArranging { menu(direction, port) } }
            }
        }
    }

    // MARK: - Actions - Drawing

    private func step(
        _ direction: BrowserSidebarNavigationControl, _ port: BrowserSidebarNavigationPort
    ) -> some View {
        Button {
            direction.navigate(port)
        } label: {
            Label {
                Text(direction.accessibilityLabel)
            } icon: {
                Image(systemName: direction.systemImage)
            }
        }
        .disabled(!direction.isAvailable(port) && !context.isArranging)
        .accessibilityIdentifier(direction.accessibilityIdentifier)
    }

    @ViewBuilder private func menu(
        _ direction: BrowserSidebarNavigationControl, _ port: BrowserSidebarNavigationPort
    ) -> some View {
        BrowserNavigationHistoryMenu(
            items: direction.history(port), emptyTitle: direction.emptyHistoryTitle,
            action: { direction.navigateToItem(port, $0) }, showFullHistory: port.showHistory
        )
        .tint(.primary)
        MobileLayoutMenuEnding(context: context)
    }
}
