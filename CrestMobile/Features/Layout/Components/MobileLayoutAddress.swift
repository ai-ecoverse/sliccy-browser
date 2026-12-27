import SwiftUI

/// The address field across a bar or on a line of a side, with the buttons its
/// layout has it hold at either end.
struct MobileLayoutAddress: View {
    // MARK: - Static Variables

    private static let heldSize = CGSize(
        width: BrowserSidebarAddressFieldMetrics.securityControlSize, height: CrestLayout.minimumHitTarget)

    // MARK: - Variables

    let piece: LayoutPiece
    let context: MobileLayoutPieceContext

    var body: some View {
        BrowserSidebarAddressField(configuration: context.addressConfiguration(holding: held), heldButton: draw)
            .modifier(SurfaceToneAppearance())
    }

    // MARK: - Actions - Drawing

    private func draw(_ button: BrowserAddressHeldButtons.Button) -> some View {
        let session = context.model.windowLayout.editing
        return content(button)
            .modifier(MobileLayoutLanding(isLanding: session.lands(as: button.held.id)))
            .modifier(MobileLayoutPieceFrame(piece: button.held.id, session: session))
    }

    @ViewBuilder private func content(_ button: BrowserAddressHeldButtons.Button) -> some View {
        if button.held.command == .showSiteControls {
            MobileLayoutSiteControlsButton(form: .row, context: context, size: Self.heldSize)
        } else {
            MobileLayoutHeldButton(held: button.held, size: Self.heldSize, context: context)
        }
    }

    // MARK: - Actions - Reading

    private var held: BrowserAddressHeldButtons {
        let buttons = piece.holds ?? []
        return BrowserAddressHeldButtons(
            leading: buttons.filter(\.leads).map { BrowserAddressHeldButtons.Button(held: $0, showsOnHover: false) },
            trailing: buttons.filter { !$0.leads }.map {
                BrowserAddressHeldButtons.Button(held: $0, showsOnHover: false)
            })
    }
}

/// A button inside the address field, small enough to stand at its end.
private struct MobileLayoutHeldButton: View {
    // MARK: - Variables

    let held: LayoutHeldButton
    let size: CGSize
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserCommandContext) private var commands

    var body: some View {
        let action = MobileLayoutAction.of(held.command, in: context, commands: commands)
        if action.isAvailable || !held.hides {
            Button {
                action.run(nil)
            } label: {
                Label {
                    Text(action.title)
                } icon: {
                    Image(systemName: action.symbol)
                }
            }
            .labelStyle(.iconOnly)
            .font(CrestTypography.compactControlGlyph)
            .buttonStyle(CrestChromeButtonStyle(controlSize: size, tint: .secondary))
            .disabled(!action.isAvailable)
        }
    }
}
