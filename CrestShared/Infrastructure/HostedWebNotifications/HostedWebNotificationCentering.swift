@MainActor
protocol BrowserHostedWebNotificationCentering: AnyObject {
    func currentAuthorization() async -> BrowserSystemAuthorization
    func requestAuthorization() async -> BrowserSystemAuthorization
    func add(
        _ delivery: BrowserHostedWebNotificationDelivery,
        eventHandler: @escaping @MainActor (BrowserHostedWebNotificationEvent) -> Void
    ) async throws
    func remove(identifier: String) async
}

extension BrowserHostedWebNotificationCentering {
    /// Shows `delivery` through the system, its title and body cut to what a
    /// notification holds, while `isCurrent` holds: the system must let Crest
    /// show notifications, and one that stops being current while the system
    /// answers is taken down again. A system that has not decided is asked
    /// only when `asksSystem`, for a notification no page prompt stands
    /// behind; a system that refused is left alone. `eventHandler` hears a
    /// click. Answers whether it shows.
    func show(
        _ delivery: BrowserHostedWebNotificationDelivery,
        askingSystem asksSystem: Bool = false,
        while isCurrent: @MainActor () -> Bool,
        eventHandler: @escaping @MainActor (BrowserHostedWebNotificationEvent) -> Void
    ) async -> Bool {
        guard isCurrent(), await systemAuthorizes(asking: asksSystem, while: isCurrent), isCurrent() else {
            return false
        }
        let shown = BrowserHostedWebNotificationDelivery(
            identifier: delivery.identifier,
            title: String(delivery.title.prefix(BrowserHostedWebNotificationDelivery.maximumTitleLength)),
            body: String(delivery.body.prefix(BrowserHostedWebNotificationDelivery.maximumBodyLength)),
            origin: delivery.origin, isSilent: delivery.isSilent, extensionName: delivery.extensionName)
        do {
            try await add(shown, eventHandler: eventHandler)
        } catch {
            return false
        }
        guard isCurrent() else {
            await remove(identifier: delivery.identifier)
            return false
        }
        return true
    }

    /// Whether the system lets Crest show notifications, asking the person
    /// when `asks` and it has not decided. The answer lasts for all of Crest,
    /// so a notification that stopped being current while the system reported
    /// where it stands does not ask. Nothing here offers to undo a refusal:
    /// no page is waiting on the answer.
    private func systemAuthorizes(asking asks: Bool, while isCurrent: @MainActor () -> Bool) async -> Bool {
        let authorization = await currentAuthorization()
        guard asks, isCurrent() else { return authorization == .authorized }
        return await authorization.authorizes(
            through: BrowserSystemAuthorizationAccess(
                current: { [self] in await currentAuthorization() },
                request: { [self] in await requestAuthorization() },
                recover: {}))
    }
}
