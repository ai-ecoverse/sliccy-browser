import SwiftUI

/// The popovers a chip's menu opens to change what the chip stands for: its
/// name, its icon or its color. A chip may be too narrow to hold a field, so
/// it asks for the name in one too, where a row of the sidebar is renamed in
/// place. They stand on the chip only while one of them is asked for.
struct BrowserLayoutChipEditor: ViewModifier {
    // MARK: - Variables

    let edits: BrowserLayoutChipEdits?
    @Binding var field: BrowserLayoutChipEdits.Field?
    let anchor: BrowserLayoutAnchor

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.background {
            if let edits, field != nil {
                BrowserLayoutChipEditorPopovers(edits: edits, field: $field, arrowEdge: anchor.openingEdge)
            }
        }
    }
}

private struct BrowserLayoutChipEditorPopovers: View {
    // MARK: - Variables

    let edits: BrowserLayoutChipEdits
    @Binding var field: BrowserLayoutChipEdits.Field?
    let arrowEdge: Edge

    /// Whether the view they come from is in the window, which a popover
    /// asked for with it would miss.
    @State private var isReady = false

    // MARK: - Actions - Presentation

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .crestPopover(isPresented: shows(.name), arrowEdge: arrowEdge) {
                BrowserLayoutChipNameField(prompt: edits.namePrompt, name: edits.name, rename: edits.rename) {
                    field = nil
                }
            }
            .browserIconCustomizationPopover(edits.icon(shows(.icon)), arrowEdge: arrowEdge)
            .crestPopover(isPresented: shows(.color), arrowEdge: arrowEdge) {
                if let coloring = edits.coloring {
                    BrowserFolderColorPicker(
                        color: coloring.color, title: coloring.title, showsReset: coloring.reset != nil,
                        resetTitle: coloring.resetTitle, reset: coloring.reset)
                }
            }
            .onAppear { isReady = true }
    }

    private func shows(_ shown: BrowserLayoutChipEdits.Field) -> Binding<Bool> {
        Binding(
            get: { isReady && field == shown },
            set: { if !$0, field == shown { field = nil } })
    }
}

/// The field a chip's popover takes a new name in. Return, or a click away
/// from the popover, keeps the name, and Escape leaves the old one, as in the
/// sidebar's rows; a name left empty goes back to the page's own.
private struct BrowserLayoutChipNameField: View {
    // MARK: - Static Variables

    private static let width: CGFloat = 220

    // MARK: - Variables

    let prompt: LocalizedStringKey
    let name: String
    let rename: (String) -> Void
    let close: () -> Void

    @State private var draft: String
    @State private var isCancelled = false
    @FocusState private var isFocused: Bool

    // MARK: - Initializers

    init(
        prompt: LocalizedStringKey, name: String, rename: @escaping (String) -> Void, close: @escaping () -> Void
    ) {
        self.prompt = prompt
        self.name = name
        self.rename = rename
        self.close = close
        _draft = State(initialValue: name)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        TextField(prompt, text: $draft)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .crestFieldSurface(isFocused: isFocused)
            .frame(width: Self.width)
            .padding(CrestSpacing.medium)
            .onSubmit(close)
            .onKeyPress(.escape) {
                isCancelled = true
                close()
                return .handled
            }
            .onAppear {
                // The field joins the popover's window on the next pass,
                // which is when it can take the focus.
                Task { @MainActor in isFocused = true }
            }
            .onDisappear {
                if !isCancelled, draft != name { rename(draft) }
            }
    }
}
