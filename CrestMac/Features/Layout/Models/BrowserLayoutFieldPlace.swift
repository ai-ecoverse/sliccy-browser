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

    /// A field a bar shows, and where it stands.
    private struct Field {
        let id: UUID
        let place: Place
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
    /// The fields the bars show, the newest last, whose place is the
    /// window's. Two are shown while a field moves between bars, and the one
    /// going away may still move after the other has arrived.
    private var fields: [Field] = []

    // MARK: - Actions - Presentation

    /// Whether the whole field is on screen in a window of `size`, as one in
    /// a bar that hides past its edge is not.
    func isInView(of size: CGSize) -> Bool {
        guard !fields.isEmpty, let place else { return false }
        return CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1).contains(place.frame)
    }

    // MARK: - Mutators

    func stand(_ id: UUID, at frame: CGRect, along edge: LayoutEdge) {
        let field = Field(id: id, place: Place(frame: frame, edge: edge))
        if let index = fields.firstIndex(where: { $0.id == id }) {
            fields[index] = field
        } else {
            fields.append(field)
        }
        place = fields.last?.place
    }

    func leave(_ id: UUID) {
        fields.removeAll { $0.id == id }
        if let newest = fields.last { place = newest.place }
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
