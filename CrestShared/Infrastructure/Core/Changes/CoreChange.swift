import Foundation

// MARK: - Types

/// A batch changed which Spaces may show notifications: a Space locked, went
/// away, or changed its permission choices.
struct NotificationAccessChanged: FollowedEvent {}

/// What one batch of changes tells those who follow it, which `CrestCore`
/// hands them once `state` has applied the whole batch. Each change notes
/// itself here as it applies.
struct CoreChangeBatch {
    /// The navigations and icons the core recorded from pages' reports.
    var pageRecords = Engines.PageRecords()
    /// The appearance the batch left.
    var deviceAppearance: DeviceAppearance?
    /// The pages whose engine the batch changed.
    var movedPages: [UUID] = []
    var notificationAccessChanged = false
    /// The events told one by one, in order, by their type.
    private var events: [ObjectIdentifier: [Any]] = [:]

    /// Whether every event noted was taken.
    var isTold: Bool { events.isEmpty }

    /// Notes an event for those who hear its `kind`.
    mutating func note<Event>(_ event: Event, as kind: Event.Type) {
        events[ObjectIdentifier(kind), default: []].append(event)
    }

    /// Takes out the events of one kind, in the order they were noted.
    mutating func take<Event>(_ kind: Event.Type) -> [Event] {
        guard !events.isEmpty else { return [] }
        return events.removeValue(forKey: ObjectIdentifier(kind))?.compactMap { $0 as? Event } ?? []
    }
}

/// A change the core published. It applies itself to the read model, and it
/// notes in its batch what it tells those who follow the batch, so
/// `CrestCore` hands each follower what it hears without picking changes
/// apart. The generator makes every change adopt it; each change's own file
/// implements it.
protocol CoreChange {
    /// Applies the change to the read model.
    @MainActor func apply(to state: CoreState)

    /// Applies the change to `core`'s read model, as `apply(to:)` does, and
    /// notes in `batch` what it tells those who follow the batch, or tells
    /// `core` itself what it must hear at once. Most changes tell no one, so
    /// by default this only applies the change.
    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch)

    /// Notes in `receipts` what the change tells the cloud transport whose
    /// intent it answers. Most changes tell it nothing, so by default this
    /// notes nothing.
    func note(in receipts: inout CloudTransportReceipts)
}

extension CoreChange {
    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
    }

    func note(in receipts: inout CloudTransportReceipts) {}
}
