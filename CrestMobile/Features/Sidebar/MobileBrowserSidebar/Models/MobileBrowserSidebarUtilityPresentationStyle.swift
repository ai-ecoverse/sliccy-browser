/// Where the Space's Library comes up.
///
/// A sidebar standing beside a page has room to swap its own body for the
/// Library and keeps the reader in place. A sidebar that *is* the screen has
/// nowhere to put it except over itself, so it presents a sheet and leaves its
/// tabs underneath. This is the choice each placement makes, not a device: the
/// same build makes it both ways in one session.
struct MobileBrowserSidebarUtilityPresentationStyle: Equatable, Sendable {
    // MARK: - Static Variables

    static let inline = MobileBrowserSidebarUtilityPresentationStyle(
        name: "inline",
        presents: { surface, view in
            // A toolbar keeps controls that open the Library in reach while
            // the sidebar it opens in is hidden.
            surface.revealSidebar()
            surface.utilityPresentation.present(view)
        },
        shows: { $0.utilityPresentation.surface != nil },
        closes: { $0.utilityPresentation.dismiss() }
    )
    static let sheet = MobileBrowserSidebarUtilityPresentationStyle(
        name: "sheet",
        presents: { surface, view in surface.presentSpaceSheet(view) },
        shows: { $0.showsSpaceSheet },
        closes: { $0.dismissSpaceSheet() }
    )

    // MARK: - Variables

    let name: String
    private let presents: @MainActor @Sendable (MobileBrowserSidebarSurface, BrowserUtilitySurface) -> Void
    private let shows: @MainActor @Sendable (MobileBrowserSidebarSurface) -> Bool
    private let closes: @MainActor @Sendable (MobileBrowserSidebarSurface) -> Void

    // MARK: - Initializers

    private init(
        name: String,
        presents: @escaping @MainActor @Sendable (MobileBrowserSidebarSurface, BrowserUtilitySurface) -> Void,
        shows: @escaping @MainActor @Sendable (MobileBrowserSidebarSurface) -> Bool,
        closes: @escaping @MainActor @Sendable (MobileBrowserSidebarSurface) -> Void
    ) {
        self.name = name
        self.presents = presents
        self.shows = shows
        self.closes = closes
    }

    // MARK: - Actions - Library

    /// Brings the Library up where this style puts it, on `view`.
    @MainActor
    func present(_ view: BrowserUtilitySurface, from surface: MobileBrowserSidebarSurface) {
        presents(surface, view)
    }

    /// Whether the Library is up.
    @MainActor
    func showsLibrary(in surface: MobileBrowserSidebarSurface) -> Bool {
        shows(surface)
    }

    /// Opens the Library on all it keeps, or puts it away.
    @MainActor
    func toggleLibrary(from surface: MobileBrowserSidebarSurface) {
        if shows(surface) {
            closes(surface)
        } else {
            presents(surface, .library)
        }
    }

    // MARK: - Actions - Identity

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.name == rhs.name
    }
}
