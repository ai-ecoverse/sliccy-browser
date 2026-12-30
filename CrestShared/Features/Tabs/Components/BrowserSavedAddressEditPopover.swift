import SwiftUI

/// The popover a saved or pinned tab's menu opens to type the address the
/// tab belongs to, from the row, tile or chip that shows the tab. Return
/// keeps what was typed, and Escape or a click away leaves the address as it
/// was. Text the tab can't take stays in the field, with what is wrong with
/// it, so it can be put right.
struct BrowserSavedAddressEditPopover: ViewModifier {
    // MARK: - Types

    /// The tab a menu asked to edit, and the saved address it had then.
    struct Request: Equatable {
        let tabID: UUID
        let address: String
    }

    // MARK: - Variables

    /// The tab the view shows. A request for another, as a row a list
    /// handed to the next tab still holds, opens nothing here.
    let tabID: UUID
    /// What a menu asked to edit, or nil while the popover is closed.
    @Binding var request: Request?
    /// The edge the popover's arrow takes on the Mac, as the icon picker of
    /// the same row, tile or chip does.
    var macArrowEdge: Edge = .trailing
    /// Gives the tab the address, or says why it can't have it.
    let save: (String) -> String?

    /// Elsewhere the system fits the popover on whichever side has room.
    private var arrowEdge: Edge? {
        #if os(macOS)
            macArrowEdge
        #else
            nil
        #endif
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { request?.tabID == tabID },
            set: { if !$0 { request = nil } }
        )
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .crestPopover(isPresented: isPresented, arrowEdge: arrowEdge) {
                if let request, request.tabID == tabID {
                    BrowserSavedAddressField(address: request.address, save: save) { self.request = nil }
                        .presentationCompactAdaptation(.popover)
                }
            }
            .onChange(of: tabID) { request = nil }
    }
}

/// The titled field the popover takes the address in.
private struct BrowserSavedAddressField: View {
    // MARK: - Static Variables

    /// A popover beside a tab on iPhone has less room than one on the Mac.
    #if os(macOS)
        private static let width: CGFloat = 320
    #else
        private static let width: CGFloat = 260
    #endif

    // MARK: - Variables

    let address: String
    let save: (String) -> String?
    let close: () -> Void

    @State private var draft: String
    /// Why the address last typed was refused, until the text changes.
    @State private var refusal: String?

    // MARK: - Initializers

    init(address: String, save: @escaping (String) -> String?, close: @escaping () -> Void) {
        self.address = address
        self.save = save
        self.close = close
        _draft = State(initialValue: address)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small) {
            Text("Saved URL")
                .font(.subheadline.weight(.semibold))
            BrowserPlatformSavedAddressField(text: $draft, submit: submit, cancel: close)
                .onChange(of: draft) { refusal = nil }
            if let refusal {
                Text(verbatim: refusal)
                    .font(.footnote)
                    .foregroundStyle(CrestColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("saved-address-refusal")
            }
        }
        .frame(width: Self.width)
        .padding(CrestSpacing.medium)
    }

    // MARK: - Actions - Saving

    /// Closes once the tab has the address. A refused one stays to be put
    /// right.
    private func submit() {
        if draft != address, let refusal = save(draft) {
            self.refusal = refusal
            AccessibilityNotification.Announcement(refusal).post()
            return
        }
        close()
    }
}

#if DEBUG
    #Preview("Component") {
        BrowserSavedAddressField(address: "https://meet.google.com/new", save: { _ in nil }, close: {})
    }

    #Preview("Refused") {
        BrowserSavedAddressField(
            address: "https://meet.google.com/new", save: { _ in "Enter a website address." }, close: {})
    }
#endif
