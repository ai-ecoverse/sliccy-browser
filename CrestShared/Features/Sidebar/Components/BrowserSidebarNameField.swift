import SwiftUI

/// The field a tab, split, folder or group is renamed in, where the sidebar
/// draws its name. It has the keyboard's focus as it appears; Return or leaving
/// it commits the edit, and Escape abandons it. The window's sidebar knows of
/// the field while it shows, so that nothing scrolls the list under it.
///
/// The field keeps its focus itself rather than the row or folder around it. A
/// view that holds focus state is drawn again whenever focus anywhere in the
/// window changes, and focus changes each time the sidebar makes or drops a row
/// as it scrolls, so a row that held it was drawn again on almost every frame
/// of a scroll.
struct BrowserSidebarNameField: View {
    // MARK: - Variables

    /// What the field asks for, such as a tab's name.
    let prompt: LocalizedStringKey
    @Binding var draft: String
    /// Ends the edit with the draft as the name. Each owner checks that its edit
    /// is still the one under way, so an edit already ended stays ended.
    let commit: () -> Void
    /// Ends the edit and keeps the name as it was.
    let cancel: () -> Void

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @FocusState private var isFocused: Bool
    @State private var selection: TextSelection?
    /// What the sidebar knows this field by.
    @State private var id = UUID()

    // MARK: - Actions - Drawing

    var body: some View {
        TextField(prompt, text: $draft, selection: $selection)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit(commit)
            .onKeyPress(.escape) {
                cancel()
                return .handled
            }
            .onAppear {
                sidebarInteraction?.beginNamingRow(in: id)
                // The field joins the window on the next pass, which is when
                // it can take the focus.
                Task { @MainActor in isFocused = true }
            }
            .onChange(of: isFocused) { _, isFocused in
                if isFocused { selectWholeName() } else { commit() }
            }
            .onDisappear { sidebarInteraction?.endNamingRow(in: id) }
    }

    // MARK: - Actions - Selection

    /// Selects the whole name as the edit begins, so typing replaces it on every
    /// platform, once the field has it, which it takes as focus arrives.
    private func selectWholeName() {
        Task { @MainActor in
            await Task.yield()
            guard !draft.isEmpty else { return }
            selection = TextSelection(range: draft.startIndex..<draft.endIndex)
        }
    }
}
