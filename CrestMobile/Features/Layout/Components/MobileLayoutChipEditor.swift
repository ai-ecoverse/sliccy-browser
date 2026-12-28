import SwiftUI

/// The popovers a chip's menu opens to change what the chip stands for: its
/// name, its icon or its color. A chip may be too narrow to hold a field, so
/// it asks for the name in one too, where a row of the sidebar is renamed in
/// place.
struct MobileLayoutChipEditor: ViewModifier {
    // MARK: - Variables

    let edits: BrowserLayoutChipEdits?
    @Binding var field: BrowserLayoutChipEdits.Field?

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content.background {
            if let edits {
                Color.clear
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .crestPopover(isPresented: shows(.name), arrowEdge: .top) {
                        MobileLayoutChipNameField(edits: edits) { field = nil }
                    }
                    .browserIconCustomizationPopover(edits.icon(shows(.icon)), arrowEdge: .top)
                    .crestPopover(isPresented: shows(.color), arrowEdge: .top) {
                        if let coloring = edits.coloring {
                            BrowserFolderColorPicker(
                                color: coloring.color, title: coloring.title, showsReset: coloring.reset != nil,
                                resetTitle: coloring.resetTitle, reset: coloring.reset)
                        }
                    }
            }
        }
    }

    private func shows(_ shown: BrowserLayoutChipEdits.Field) -> Binding<Bool> {
        Binding(get: { field == shown }, set: { if !$0, field == shown { field = nil } })
    }
}

/// The field a chip's popover takes a new name in. The old name is selected as
/// it opens, as in the sidebar's rows, so typing replaces it. Return, or a tap
/// away from the popover, keeps the name; one left empty goes back to the
/// page's own.
private struct MobileLayoutChipNameField: View {
    // MARK: - Static Variables

    private static let width: CGFloat = 260

    // MARK: - Variables

    let edits: BrowserLayoutChipEdits
    let close: () -> Void

    @State private var draft: String
    @State private var selection: TextSelection?
    @FocusState private var isFocused: Bool

    // MARK: - Initializers

    init(edits: BrowserLayoutChipEdits, close: @escaping () -> Void) {
        self.edits = edits
        self.close = close
        _draft = State(initialValue: edits.name)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        TextField(edits.namePrompt, text: $draft, selection: $selection)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .submitLabel(.done)
            .crestFieldSurface(isFocused: isFocused)
            .frame(width: Self.width)
            .padding(CrestSpacing.medium)
            .onSubmit(close)
            .task {
                isFocused = true
                // The field takes a selection once it has the focus.
                await Task.yield()
                guard !draft.isEmpty else { return }
                selection = TextSelection(range: draft.startIndex..<draft.endIndex)
            }
            .onDisappear { if draft != edits.name { edits.rename(draft) } }
    }
}
