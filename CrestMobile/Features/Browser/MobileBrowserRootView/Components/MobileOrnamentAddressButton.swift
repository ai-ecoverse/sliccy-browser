import SwiftUI

/// The shown page's address in the window's ornament while the sidebar, whose
/// field shows it, is hidden: the site's domain, or Search without one. It
/// opens the address to edit, as the field does.
struct MobileOrnamentAddressButton: View {
    // MARK: - Static Variables

    /// The widest a long domain runs before it truncates, so it never crowds
    /// the controls beside it out of the toolbar.
    private static let maximumTitleWidth: CGFloat = 150

    // MARK: - Variables

    let address: AddressLines?
    let isSecure: Bool
    let open: () -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        Button(action: open) {
            Label {
                title
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: Self.maximumTitleWidth)
            } icon: {
                Image(systemName: isSecure ? "lock.fill" : "magnifyingglass")
            }
            .labelStyle(.titleAndIcon)
        }
        .accessibilityIdentifier("ornament-address")
    }

    private var title: Text {
        guard let address else { return Text("Search") }
        return Text(verbatim: address.domain)
    }
}
