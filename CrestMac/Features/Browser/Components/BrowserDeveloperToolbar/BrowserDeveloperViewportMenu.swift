import SwiftUI

/// The viewports the page can be previewed at, which the core lists, and the
/// fields of one the person sizes.
struct BrowserDeveloperViewportMenu: View {
    // MARK: - Variables

    @Bindable var page: BrowserPage
    let core: CrestCore
    let choose: (MenuChoice) -> Void

    @State private var width = ""
    @State private var height = ""

    // MARK: - Actions - Drawing

    var body: some View {
        viewportMenu
            .crestPopover(isPresented: $page.isCustomViewportEditorPresented, arrowEdge: .top) {
                BrowserDeveloperCustomViewportFields(width: $width, height: $height, isValid: customSize != nil) {
                    guard let customSize else { return }
                    page.developerViewport = BrowserDeveloperViewport(.custom, size: customSize)
                }
                .padding(12)
            }
            .onAppear {
                if page.choosesCustomViewport { populateCustomSize() }
            }
            .onChange(of: page.choosesCustomViewport) { _, isCustom in
                if isCustom { populateCustomSize() }
            }
    }

    private var viewportMenu: some View {
        Menu {
            CoreMenuAnswerRows(
                core: core, question: DeveloperViewportMenu(pageID: page.corePage.id, selected: selected),
                choose: choose)
        } label: {
            Label("Viewport Preview", systemImage: "macbook.and.iphone")
                .labelStyle(.iconOnly)
                .frame(height: BrowserDeveloperToolbarMetrics.buttonSize)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .foregroundStyle(page.developerViewport == nil ? Color.primary : CrestBrandTheme.accent)
        .help("Viewport Preview")
        .accessibilityLabel("Viewport Preview")
        .accessibilityValue(
            selected == .normal ? String(localized: "Off") : String(localized: selected.title)
        )
        .accessibilityIdentifier("developer-viewport-menu")
    }

    // MARK: - Actions - Size

    private var selected: DeveloperViewportPreset {
        page.choosesCustomViewport ? .custom : page.developerViewport?.preset ?? .normal
    }

    /// The size the fields say, or nil where the core takes no page that size.
    private var customSize: DeveloperViewportSize? {
        try? core.query(CustomDeveloperViewport(width: width, height: height)).size
    }

    private func populateCustomSize() {
        let size = page.developerViewport?.size ?? page.viewportSize
        width = String(Int(size.width.rounded()))
        height = String(Int(size.height.rounded()))
    }
}
