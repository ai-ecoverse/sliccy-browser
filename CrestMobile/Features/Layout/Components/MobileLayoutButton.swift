import SwiftUI

/// A button of a wide window's layout that runs a command: the sidebar's own,
/// Share, Settings, private browsing, or any other a person placed. Held, it
/// offers to change the layout.
struct MobileLayoutButton: View {
    // MARK: - Variables

    let command: BrowserCommand
    /// The symbol a piece wears that only stands for its command, such as the
    /// address field in a rail.
    var symbol: String?
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserCommandContext) private var commands
    /// Where the button lies in the window, which the share sheet points at.
    @State private var frame: CGRect?

    var body: some View {
        let action = MobileLayoutAction.of(command, in: context, commands: commands)
        button(action)
            // While the layout is arranged a button is a piece to move, and
            // none looks out of use.
            .disabled(!action.isAvailable && !context.isArranging)
            .crestAccessibilityIdentifier(action.identifier)
            .accessibilityValue(action.isOn.map { Text($0 ? "On" : "Off") } ?? Text(verbatim: ""))
    }

    // MARK: - Actions - Drawing

    @ViewBuilder private func button(_ action: MobileLayoutAction) -> some View {
        switch form {
        case .menu:
            Button {
                action.run(context.menuFrame)
            } label: {
                label(action)
            }
        case .column:
            // A bar item turns a context menu into the menu a tap opens; a
            // menu with a primary action keeps the tap for the button.
            Menu {
                MobileLayoutMenuEnding(context: context)
            } label: {
                label(action)
            } primaryAction: {
                action.run(nil)
            }
        case .row, .bar, .rail, .line:
            Button {
                action.run(frame)
            } label: {
                label(action)
            }
            .modifier(MobileLayoutButtonLook(form: form))
            .commandHelp(command, titled: String(localized: action.title))
            .contextMenu { if !context.isArranging { MobileLayoutMenuEnding(context: context) } }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: {
                frame = $0
            }
        }
    }

    private func label(_ action: MobileLayoutAction) -> some View {
        Label {
            Text(action.title)
        } icon: {
            // Only a button that is on takes a color of its own: any style set
            // here would stand over the one that dims a button out of use.
            if action.isOn == true {
                Image(systemName: symbol ?? action.symbol).foregroundStyle(context.accent)
            } else {
                Image(systemName: symbol ?? action.symbol)
            }
        }
    }
}
