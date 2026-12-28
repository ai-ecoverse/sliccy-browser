import SwiftUI

/// Tells the window's layout selection where a tile or a chip lies, for each
/// tab it shows the selection on: its own, or every tab of a closed folder.
/// Where the environment holds no selection, it tells nothing.
struct BrowserLayoutSelectionPlace: ViewModifier {
    // MARK: - Variables

    let tabIDs: [UUID]
    let cornerRadius: CGFloat
    let accent: Color
    let isPinned: Bool

    @Environment(\.browserLayoutSelection) private var selection
    @State private var holder = BrowserLayoutSelection.Holder()
    @State private var frame = CGRect.zero
    /// The selection told last, which a change of environment leaves.
    @State private var told: BrowserLayoutSelection?

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                let frame = proxy.frame(in: .global)
                guard let visible = proxy.bounds(of: .scrollView) else { return frame }
                return frame.intersection(visible.offsetBy(dx: frame.minX, dy: frame.minY))
            } action: { frame in
                self.frame = frame
                tell()
            }
            .onChange(of: tabIDs) { previous, _ in
                told?.remove(previous, by: holder)
                tell()
            }
            .onChange(of: accent) { tell() }
            .onChange(of: cornerRadius) { tell() }
            .onChange(of: selection.map(ObjectIdentifier.init)) { tell() }
            .onAppear { tell() }
            .onDisappear {
                told?.remove(tabIDs, by: holder)
                told = nil
            }
    }

    private func tell() {
        if told !== selection { told?.remove(tabIDs, by: holder) }
        told = selection
        guard let selection, !frame.isEmpty else { return }
        selection.set(
            .init(frame: frame, cornerRadius: cornerRadius, accent: accent, isPinned: isPinned), of: tabIDs,
            by: holder)
    }
}

/// Tells the window's layout selection where a piece that draws the moving
/// selection under its own tiles or chips does so, so the window lays it over
/// everything else. On a scroll view's content, that is the part of the
/// content in view: the scroll view shows nothing past its content.
struct BrowserLayoutSelectionRoom: ViewModifier {
    // MARK: - Variables

    @Environment(\.browserLayoutSelection) private var selection
    @State private var holder = BrowserLayoutSelection.Holder()
    @State private var frame = CGRect.zero
    @State private var told: BrowserLayoutSelection?

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                let frame = proxy.frame(in: .global)
                guard let visible = proxy.bounds(of: .scrollView) else { return frame }
                return frame.intersection(visible.offsetBy(dx: frame.minX, dy: frame.minY))
            } action: { frame in
                self.frame = frame
                tell()
            }
            .onChange(of: selection.map(ObjectIdentifier.init)) { tell() }
            .onAppear { tell() }
            .onDisappear {
                told?.set(room: nil, by: holder)
                told = nil
            }
    }

    private func tell() {
        if told !== selection { told?.set(room: nil, by: holder) }
        told = selection
        selection?.set(room: frame.isEmpty ? nil : frame, by: holder)
    }
}

/// The window's layout selection on its way, as a piece draws it under its
/// own tiles or chips, and nothing at rest or where the environment holds no
/// selection.
struct BrowserLayoutSelectionSlice: View {
    // MARK: - Variables

    @Environment(\.browserLayoutSelection) private var selection

    // MARK: - Actions - Presentation

    var body: some View {
        if let selection {
            BrowserSidebarSelectionGlideSlice(glide: selection.glide)
        }
    }
}
