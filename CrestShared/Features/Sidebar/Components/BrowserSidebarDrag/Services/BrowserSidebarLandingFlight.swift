import CoreGraphics
import Foundation
import Observation

/// A lift let go that flies to the slot the core placed it in: its art while
/// it flies, and the rows that stay hidden and keep its height until it
/// reaches them. Its value is stored before it is announced; see
/// `BrowserStoreFirstObservable`.
@Observable
@MainActor
final class BrowserSidebarLandingFlight {
    // MARK: - Static Variables

    /// Backstop for a landing whose animation or display callback is lost.
    private static let expiration: Duration = .seconds(1)

    // MARK: - Variables

    /// The lift's art while it flies, or nil with none in flight.
    private(set) var preview: BrowserSidebarFloatingLift? {
        get { observed(\.previewStorage, as: \.preview) }
        set { publish(newValue, into: \.previewStorage, as: \.preview) }
    }
    @ObservationIgnored private var previewStorage: BrowserSidebarFloatingLift?
    @ObservationIgnored weak var presenter: (any BrowserSidebarLandingPresenter)?
    @ObservationIgnored private var destination: BrowserSidebarDropReceipt?
    @ObservationIgnored private var rowHeights: [BrowserSidebarReorderItemID: CGFloat] = [:]
    @ObservationIgnored private var expirationTask: Task<Void, Never>?
    /// The clock the recovery deadline waits on.
    @ObservationIgnored private let clock: any Clock<Duration>

    // MARK: - Initializers

    init(clock: any Clock<Duration>) {
        self.clock = clock
    }

    // MARK: - Actions - Flying

    /// The row stays hidden during the flight, in the Space where the core
    /// placed it. A folder or Space button has its own visible surface.
    func begin(_ preview: BrowserSidebarFloatingLift, receipt: BrowserSidebarDropReceipt?) {
        guard let landing = preview.landing else { return }
        guard let receipt, presenter?.animateLanding(landing) == true else {
            presenter?.removeLanding(landing.id)
            return
        }
        destination = receipt
        if !landing.joinsSurface {
            for row in preview.previewRows where row.id.folderID != nil && receipt.rows.contains(row.id) {
                rowHeights[row.id] = row.frame.height
            }
            if preview.item.id.folderID != nil, receipt.rows.contains(preview.item.id) {
                rowHeights[preview.item.id] = preview.sourceSize.height
            }
        }
        self.preview = preview
        let clock = clock
        let id = landing.id
        expirationTask = Task { [weak self] in
            try? await clock.sleep(for: Self.expiration)
            guard !Task.isCancelled else { return }
            self?.finish(id)
        }
    }

    func reveal(_ id: UUID) {
        guard preview?.landing?.id == id else { return }
        preview?.landing?.isRevealing = true
    }

    func rowIsReady(_ id: UUID) {
        guard preview?.landing?.id == id else { return }
        presenter?.landingRowIsReady(id)
    }

    /// Finishes whichever landing is in flight.
    func finish() {
        if let id = preview?.landing?.id { finish(id) }
    }

    func finish(_ id: UUID) {
        guard preview?.landing?.id == id else { return }
        expirationTask?.cancel()
        expirationTask = nil
        preview = nil
        destination = nil
        rowHeights = [:]
        presenter?.removeLanding(id)
    }

    // MARK: - Actions - Receiving rows

    func revealID(for item: BrowserSidebarReorderItem) -> UUID? {
        guard let landing = preview?.landing, receives(item.id, in: item.spaceAssignment) else { return nil }
        return landing.id
    }

    func height(for item: BrowserSidebarReorderItem) -> CGFloat? {
        guard preview != nil, receives(item.id, in: item.spaceAssignment) else { return nil }
        return rowHeights[item.id]
    }

    func holdsHeight(for folder: BrowserFolderRuntimeAssignment) -> Bool {
        preview != nil && destination?.assignment.spaceID == folder.spaceID
            && destination?.assignment.profileID == folder.profileID && rowHeights[.folder(folder.folderID)] != nil
    }

    /// Whether the row `id` of `space` waits out of sight for the lift
    /// landing on it.
    func hides(_ id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> Bool {
        preview?.landing?.isRevealing == false && receives(id, in: space)
    }

    private func receives(_ id: BrowserSidebarReorderItemID, in space: BrowserSpaceRuntimeAssignment) -> Bool {
        preview?.landing?.joinsSurface == false && destination?.assignment == space
            && destination?.rows.contains(id) == true
    }
}

extension BrowserSidebarLandingFlight: BrowserStoreFirstObservable {}
