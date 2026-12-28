import SwiftUI

/// Draws chrome that stays in place over the Space pager in the scheme of the
/// Space it shows, turning to the next Space's as a slide sets off rather than
/// once the slide has landed and the window selects it.
struct SpacePagerColorScheme: ViewModifier {
    // MARK: - Variables

    let spaces: [SpaceModel]
    /// The Space the window shows.
    let shown: SpaceModel?

    @Environment(\.spacePagerPresentation) private var presentation
    @State private var heading = SpacePagerHeading()

    /// The Space the chrome wears: the one the pager is on its way to, while
    /// it moves, else the one the window shows.
    private var worn: SpaceModel? {
        heading.spaceID.flatMap { id in spaces.first { $0.id == id } } ?? shown
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .modifier(SpaceColorScheme(space: worn))
            .onAppear { heading.connect(presentation) }
            .onChange(of: presentation.map(ObjectIdentifier.init)) { _, _ in heading.connect(presentation) }
            .onDisappear { heading.disconnect() }
    }
}
