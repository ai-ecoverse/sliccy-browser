import SwiftUI

/// Where the window's address field stands along its top or bottom, which the
/// command palette opens at.
///
/// The field says so itself as it moves, and only what reads the place is
/// drawn again, so the window never is for it.
@MainActor
@Observable
final class BrowserLayoutFieldPlace {
    // MARK: - Types

    /// A field's frame in its window, and the edge its bar runs along.
    struct Place: Equatable {
        let frame: CGRect
        let edge: LayoutEdge
    }

    // MARK: - Variables

    /// The field's place, nil until a bar shows one. It stays where the last
    /// field stood once that goes, so a palette open there keeps still, and
    /// keeps the keyboard, while the field moves to another row or goes.
    private(set) var place: Place? {
        get { observed(\.placeStorage, as: \.place) }
        set { publish(newValue, into: \.placeStorage, as: \.place) }
    }
    @ObservationIgnored private var placeStorage: Place?
    /// The field that stands there, or nil while no bar shows one. One going
    /// away as another arrives, as a field moved between bars does, leaves
    /// the other's place alone.
    @ObservationIgnored private var field: UUID?

    // MARK: - Actions - Presentation

    /// Whether the whole field is on screen in a window of `size`, as one in
    /// a bar that hides past its edge is not.
    func isInView(of size: CGSize) -> Bool {
        guard field != nil, let place else { return false }
        return CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1).contains(place.frame)
    }

    // MARK: - Mutators

    func stand(_ field: UUID, at frame: CGRect, along edge: LayoutEdge) {
        self.field = field
        place = Place(frame: frame, edge: edge)
    }

    func leave(_ field: UUID) {
        guard self.field == field else { return }
        self.field = nil
    }
}

extension BrowserLayoutFieldPlace: BrowserStoreFirstObservable {}

/// Keeps `place` where the address field it is on stands in its bar.
struct BrowserLayoutFieldPlacing: ViewModifier {
    // MARK: - Variables

    /// Nil for a field that only draws, as one beside the shown page does.
    let place: BrowserLayoutFieldPlace?

    @Environment(\.browserLayoutEdge) private var edge
    @State private var identity = UUID()

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: { frame in
                guard let place, let edge else { return }
                place.stand(identity, at: frame, along: edge)
            }
            .onDisappear { place?.leave(identity) }
    }
}
