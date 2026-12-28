import SwiftUI

/// The address field as the layout editor draws it: the sidebar's own field
/// showing the address the window's field shows, still, with none of the
/// page's controls, so the editor never becomes a second place a site's
/// prompt opens from. A button carried out of the field or into it leaves a
/// gap where it stood or would land.
struct BrowserLayoutAddressPicture: View {
    // MARK: - Variables

    let context: BrowserLayoutPieceContext
    /// The field the picture draws, whose buttons it shows.
    let piece: LayoutPiece

    /// A morph of its own, so the picture never stands in for the window's
    /// field when the command palette opens.
    @Namespace private var morph
    /// What the editor carries, which the field leaves a gap for.
    @Environment(\.browserLayoutCarried) private var carried

    // MARK: - Actions - Presentation

    var body: some View {
        if let space = context.model.browser.shownSpace {
            BrowserSidebarAddressField(configuration: configuration(in: space)) {
                EmptyView()
            } trailingAccessory: {
                EmptyView()
            } heldButton: { button in
                Image(systemName: button.held.part.symbol)
                    .font(.system(size: BrowserTabTrailingControlMetrics.pointer.glyphSize, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(
                        width: BrowserSiteControlMetrics.triggerSize.width,
                        height: BrowserSiteControlMetrics.triggerSize.height
                    )
                    .modifier(BrowserLayoutEditorHidingMark(isOn: button.held.hides))
                    .opacity(carried.contains(button.held.id) ? 0 : button.held.showsOnHover ? 0.45 : 1)
            }
            .modifier(SurfaceToneAppearance())
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(LayoutPieceKind.addressField.title))
        }
    }

    private func configuration(in space: SpaceModel) -> BrowserSidebarAddressFieldConfiguration {
        let model = context.model
        let page = model.pages.activePage
        let tab = model.browser.selectedTabID(in: space.id).flatMap { space.shownTab($0) }
        return BrowserSidebarAddressFieldConfiguration(
            text: .constant(model.addressBinding.wrappedValue),
            isEditing: .constant(false),
            displayAddress: page?.live.displayAddress ?? tab?.displayAddress,
            isSecure: PageSecurity.isSecure(page: page?.live, storedAddress: tab?.url),
            progress: 0,
            isLoading: false,
            hasResidentPage: page != nil,
            hasActiveSite: false,
            capabilities: BrowserInteractionCapabilities(),
            activate: nil,
            submit: {},
            morphNamespace: morph,
            spaceID: space.id,
            spaceHasAddress: tab?.url?.isEmpty == false,
            // The editor narrows a crowded row's field further than a window
            // does, which folds its neighbours into More.
            promptSymbol: piece.part.symbol,
            ownAccent: space.settings.paint.primary,
            heldButtons: heldButtons
        )
    }

    /// The buttons the field holds, still: one shown on hover keeps its
    /// place, faint, so the picture shows where it floats.
    private var heldButtons: BrowserAddressHeldButtons {
        let held = context.plan.heldButtons(of: piece)
        func placed(_ button: LayoutHeldButton) -> BrowserAddressHeldButtons.Button {
            BrowserAddressHeldButtons.Button(held: button, showsOnHover: false)
        }
        return BrowserAddressHeldButtons(
            leading: held.filter(\.leads).map(placed), trailing: held.filter { !$0.leads }.map(placed))
    }
}
