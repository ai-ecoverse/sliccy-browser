import SwiftUI

/// The buttons of a group in one line, sharing its room evenly: side by side
/// across a row, and one over another down a rail. Buttons standing over one
/// another within a row would be too small for a finger, so the split a person
/// chose on a Mac stays with the group and draws only there. As one leaves
/// while its command can't run, the others fill the group, which keeps its
/// size.
struct MobileLayoutButtonGroup: View {
    // MARK: - Variables

    let piece: LayoutPiece
    let form: MobileLayoutPieceForm
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserCommandContext) private var commands

    // MARK: - Actions - Drawing

    var body: some View {
        let buttons = context.shownButtons(of: piece, commands: commands)
        switch form {
        case .row, .bar:
            HStack(spacing: form == .bar ? MobileLayoutBar.spacing : MobileLayoutSideLines.spacing) {
                ForEach(buttons) { button in
                    view(of: button).frame(minWidth: MobileLayoutButtonLook.size.width, maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .contain)
        case .rail, .line:
            VStack(spacing: MobileLayoutSideLines.spacing) {
                ForEach(buttons) { button in
                    view(of: button).frame(minHeight: MobileLayoutButtonLook.size.height, maxHeight: .infinity)
                }
            }
            .accessibilityElement(children: .contain)
        case .column, .menu:
            ForEach(buttons) { view(of: $0) }
        }
    }

    private func view(of button: LayoutPiece) -> some View {
        MobileLayoutPieceView(piece: button, form: form, context: context)
            .modifier(MobileLayoutLanding(isLanding: context.model.windowLayout.editing.lands(as: button.id)))
    }
}
