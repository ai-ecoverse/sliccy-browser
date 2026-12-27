import SwiftUI

/// Where everything the editor can pick up stands, in the window.
///
/// A piece that changes its place in the bar is drawn anew there while its old
/// drawing fades out, and both say where they are. The newest one is right.
struct MobileBarFrames {
    // MARK: - Types

    private struct Report {
        /// The drawing that said it.
        let source: Namespace.ID
        var frame: CGRect
    }

    // MARK: - Variables

    private var reports: [MobileBarSpot: [Report]] = [:]

    // MARK: - Actions

    subscript(spot: MobileBarSpot) -> CGRect? { reports[spot]?.last?.frame }

    mutating func keep(_ frame: CGRect, of spot: MobileBarSpot, from source: Namespace.ID) {
        if let index = reports[spot]?.firstIndex(where: { $0.source == source }) {
            reports[spot]?[index].frame = frame
        } else {
            reports[spot, default: []].append(Report(source: source, frame: frame))
        }
    }

    mutating func forget(_ spot: MobileBarSpot, from source: Namespace.ID) {
        reports[spot]?.removeAll { $0.source == source }
    }
}

/// Tells the bar's editor where a piece stands.
struct MobileBarSpotMark: ViewModifier {
    // MARK: - Variables

    let spot: MobileBarSpot
    let editing: MobileBarEditing

    @Namespace private var source

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { [source] frame in
                editing.place(spot, at: frame, from: source)
            }
            .onDisappear { editing.forget(spot, from: source) }
    }
}
