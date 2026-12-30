#if CREST_CHROMIUM_HOST
    import AppKit
    import Foundation

    /// Worker and extension notifications live with their profile while the
    /// app runs. Every delivery and click rechecks the core's access decision.
    /// An extension's notification asks the system when it has not decided
    /// whether Crest may show notifications: unlike a site, an extension is
    /// never allowed through a page prompt that asks the system first.
    @MainActor
    final class ChromiumProfileNotifications {
        // MARK: - Types

        private struct Posted {
            let generation: UUID
            let notification: ProfileNotificationPosted
        }

        // MARK: - Static Variables

        /// The most notifications Crest keeps up for the profiles at once; a
        /// new one past it is declined.
        private static let maximumPosted = 256

        // MARK: - Variables

        private let core: CrestCore
        private let center: any BrowserHostedWebNotificationCentering
        private let pages: NativeEnginePages
        private var posted: [String: Posted] = [:]
        /// The extension's notification that may be asking the system now. One
        /// asks at a time: those posted while it is current go on without
        /// asking, so they neither ask again nor wait in `posted` for the
        /// person's answer. Once it is taken down, the next one may ask.
        private var asking: (identifier: String, generation: UUID)?

        // MARK: - Initializers

        init(core: CrestCore, center: any BrowserHostedWebNotificationCentering, pages: NativeEnginePages) {
            self.core = core
            self.center = center
            self.pages = pages
            core.follow(NotificationAccessChanged.self, owner: self) { [weak self] _ in self?.withdrawInaccessible() }
        }

        // MARK: - Actions - Delivery

        func show(_ notification: ProfileNotificationPosted) {
            let identifier = identifier(profileID: notification.profileID, notificationID: notification.notificationID)
            guard allows(notification), posted[identifier] != nil || posted.count < Self.maximumPosted else {
                answer(notification, .declined)
                return
            }
            let generation = UUID()
            if let previous = posted[identifier] {
                remove(identifier, previous.generation)
            }
            posted[identifier] = Posted(generation: generation, notification: notification)
            let delivery = BrowserHostedWebNotificationDelivery(
                identifier: systemIdentifier(identifier, generation), title: notification.title,
                body: notification.body, origin: notification.origin, isSilent: notification.silent,
                extensionName: extensionName(of: notification))
            Task { @MainActor [weak self] in
                guard let self else { return }
                let isAsked = asking.map { isCurrent($0.identifier, $0.generation) } ?? false
                let asksSystem = notification.source == .extension && !isAsked
                if asksSystem { asking = (identifier, generation) }
                // Revocation or replacement can race system delivery.
                let shown = await center.show(
                    delivery, askingSystem: asksSystem, while: { isCurrent(identifier, generation) }
                ) { [weak self] _ in
                    guard let self, isCurrent(identifier, generation) else { return }
                    posted.removeValue(forKey: identifier)
                    NSApp.activate()
                    answer(notification, .clicked)
                }
                if asking?.generation == generation { asking = nil }
                if !shown { decline(identifier, generation) }
            }
        }

        func withdraw(profileID: UUID, notificationID: String) {
            let identifier = identifier(profileID: profileID, notificationID: notificationID)
            guard let item = posted.removeValue(forKey: identifier) else { return }
            remove(identifier, item.generation)
        }

        /// The name of the extension that posted `notification`, once the core
        /// lists the profile's extensions, and nil for a worker's.
        private func extensionName(of notification: ProfileNotificationPosted) -> String? {
            guard notification.source == .extension else { return nil }
            return core.state.installedExtensions[.chromium]?[notification.profileID]?
                .first { $0.id == notification.origin.host }?.name
        }

        // MARK: - Actions - Authorization

        private func allows(_ notification: ProfileNotificationPosted) -> Bool {
            (try? core.query(
                ProfileNotificationDisplayCheck(
                    profileID: notification.profileID, origin: notification.origin, source: notification.source)
            ))?.shows == true
        }

        private func isCurrent(_ identifier: String, _ generation: UUID) -> Bool {
            guard let item = posted[identifier], item.generation == generation else { return false }
            return allows(item.notification)
        }

        private func withdrawInaccessible() {
            for (identifier, item) in posted where !allows(item.notification) {
                decline(identifier, item.generation)
            }
        }

        private func decline(_ identifier: String, _ generation: UUID) {
            guard let item = posted[identifier], item.generation == generation else { return }
            posted.removeValue(forKey: identifier)
            answer(item.notification, .declined)
            remove(identifier, generation)
        }

        private func remove(_ identifier: String, _ generation: UUID) {
            let systemIdentifier = systemIdentifier(identifier, generation)
            Task { @MainActor [center] in await center.remove(identifier: systemIdentifier) }
        }

        private func systemIdentifier(_ identifier: String, _ generation: UUID) -> String {
            "\(identifier).\(generation.uuidString)"
        }

        private func answer(_ notification: ProfileNotificationPosted, _ answer: WebNotificationAnswer) {
            pages.request(
                AnswerProfileNotification(
                    profileID: notification.profileID, notificationID: notification.notificationID, answer: answer))
        }

        private func identifier(profileID: UUID, notificationID: String) -> String {
            "profile.\(profileID.uuidString).\(notificationID)"
        }
    }
#endif
