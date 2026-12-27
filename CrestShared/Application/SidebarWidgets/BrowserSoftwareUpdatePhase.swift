import Foundation

/// Where a software update stands, from asking to check through to the
/// installed build, with how the update window and the sidebar card say so
/// and what each offers the person.
struct BrowserSoftwareUpdatePhase: Hashable, Identifiable, Sendable {
    // MARK: - Types

    /// A button in the update window, with the card action it performs.
    struct WindowButton: Sendable {
        let title: LocalizedStringResource
        let action: BrowserSidebarWidgetAction
        /// The page the button opens instead of performing its action.
        var destination: URL?
        var isProminent = false
        /// Whether Return presses the button, where the window lets it.
        var confirms = false
    }

    /// The update window's buttons, before and after the space between them.
    struct WindowButtons: Sendable {
        var leading: [WindowButton] = []
        var trailing: [WindowButton] = []
    }

    /// What a phase offers on the sidebar card for an update in it.
    typealias CardOffer = @Sendable (BrowserSoftwareUpdateWidgetSnapshot) -> Set<BrowserSidebarWidgetAction>

    /// The update window's buttons for an update in a phase, or nil where the
    /// window shows none at all.
    typealias WindowOffer = @Sendable (BrowserSoftwareUpdateWidgetSnapshot) -> WindowButtons?

    // MARK: - Static Variables

    /// While the updater works, the card and the window offer to cancel.
    private static let cancellableCardActions: CardOffer = { snapshot in
        snapshot.allowsCancellation ? [.cancelUpdate] : []
    }
    private static let cancellableWindowButtons: WindowOffer = { _ in
        WindowButtons(trailing: [WindowButton(title: "Cancel", action: .cancelUpdate)])
    }

    /// A settled outcome waits for the person to dismiss it.
    private static let settledCardActions: CardOffer = { _ in
        [.acknowledgeUpdateStatus]
    }
    private static let settledWindowButtons: WindowOffer = { _ in
        WindowButtons(trailing: [
            WindowButton(title: UpdateCommand.dismiss.title, action: .acknowledgeUpdateStatus, confirms: true)
        ])
    }

    /// Nothing is under way, so there is nothing to show.
    static let idle = BrowserSoftwareUpdatePhase(
        step: .idle, statusLabel: "Software Update")
    static let permission = BrowserSoftwareUpdatePhase(
        step: .permission, statusLabel: "Permission required",
        cardActions: { _ in [.declineAutomaticUpdateChecks, .enableAutomaticUpdateChecks] },
        windowButtons: { _ in
            WindowButtons(
                leading: [WindowButton(title: "Not Now", action: .declineAutomaticUpdateChecks)],
                trailing: [
                    WindowButton(title: "Check Automatically", action: .enableAutomaticUpdateChecks, isProminent: true)
                ])
        })
    static let checking = BrowserSoftwareUpdatePhase(
        step: .checking, statusLabel: "Checking",
        showsMessage: false, isWorking: true, isHideable: true,
        cardActions: cancellableCardActions, windowButtons: cancellableWindowButtons)
    static let available = BrowserSoftwareUpdatePhase(
        step: .available, statusLabel: "Ready to download",
        informationOnlyStatusLabel: "Website release", isTitledByUpdate: true, isHideable: true,
        cardActions: { snapshot in
            var actions: Set<BrowserSidebarWidgetAction> = []
            if snapshot.allowsSkipping { actions.insert(.dismissExactUpdate) }
            if snapshot.allowsInstallation { actions.insert(.installUpdate) }
            if snapshot.isInformationOnly, snapshot.informationURL != nil {
                actions.insert(.viewUpdateInformation)
            }
            return actions
        },
        windowButtons: { snapshot in
            let skip = WindowButton(title: "Skip This Version", action: .dismissExactUpdate)
            if snapshot.isInformationOnly, let informationURL = snapshot.informationURL {
                return WindowButtons(
                    leading: [skip],
                    trailing: [
                        WindowButton(
                            title: "View Release", action: .viewUpdateInformation, destination: informationURL,
                            isProminent: true)
                    ])
            }
            return WindowButtons(
                leading: [skip],
                trailing: [WindowButton(title: UpdateCommand.install.title, action: .installUpdate, isProminent: true)])
        })
    static let downloading = BrowserSoftwareUpdatePhase(
        step: .downloading, statusLabel: "Downloading",
        showsMessage: false, isTransferring: true, isWorking: true,
        isHideable: true, cardActions: cancellableCardActions, windowButtons: cancellableWindowButtons)
    static let extracting = BrowserSoftwareUpdatePhase(
        step: .extracting, statusLabel: "Preparing",
        showsMessage: false, isTransferring: true, isWorking: true, isHideable: true)
    static let readyToInstall = BrowserSoftwareUpdatePhase(
        step: .readyToInstall, statusLabel: "Ready to install",
        isHideable: true,
        cardActions: { snapshot in
            var actions: Set<BrowserSidebarWidgetAction> = []
            if snapshot.allowsInstallAndRelaunch {
                actions.insert(.installAndRelaunch)
            }
            if snapshot.allowsSkipping { actions.insert(.dismissExactUpdate) }
            return actions
        },
        windowButtons: { _ in
            WindowButtons(
                trailing: [WindowButton(title: "Install and Relaunch", action: .installAndRelaunch, isProminent: true)])
        })
    static let installing = BrowserSoftwareUpdatePhase(
        step: .installing, statusLabel: "Installing",
        isWorking: true, isHideable: true,
        cardActions: { snapshot in
            snapshot.allowsInstallationRetry ? [.retryUpdateInstallation] : []
        },
        windowButtons: { snapshot in
            guard snapshot.allowsInstallationRetry else { return WindowButtons() }
            return WindowButtons(
                trailing: [WindowButton(title: "Try Quitting Again", action: .retryUpdateInstallation)])
        })
    static let upToDate = BrowserSoftwareUpdatePhase(
        step: .upToDate, statusLabel: "Up to date",
        cardActions: settledCardActions, windowButtons: settledWindowButtons)
    static let failed = BrowserSoftwareUpdatePhase(
        step: .failed, statusLabel: "Update error",
        cardActions: settledCardActions, windowButtons: settledWindowButtons)
    static let installed = BrowserSoftwareUpdatePhase(
        step: .installed, statusLabel: "Installed",
        cardActions: settledCardActions, windowButtons: settledWindowButtons)
    /// Updates can't run in this build at all.
    static let unavailable = BrowserSoftwareUpdatePhase(
        step: .unavailable, statusLabel: "Unavailable")

    /// Every phase, in the order an update moves through them.
    static let all: [BrowserSoftwareUpdatePhase] = [
        idle, permission, checking, available, downloading, extracting, readyToInstall, installing, upToDate, failed,
        installed, unavailable,
    ]

    // MARK: - Variables

    let step: UpdateStep
    var name: String { step.name }
    var title: LocalizedStringResource { step.title }

    /// Whether the update's own title, when it has one, stands in for the
    /// phase's.
    let isTitledByUpdate: Bool

    /// The phase in a word or two, beside the card's progress.
    let statusLabel: LocalizedStringResource

    /// The status of a release offered only on the website, where it differs.
    let informationOnlyStatusLabel: LocalizedStringResource?

    /// Whether the card shows the update's message under the phase. A phase
    /// whose progress says enough leaves it out.
    let showsMessage: Bool

    /// Whether bytes are moving, so a measured progress has something to
    /// measure.
    let isTransferring: Bool

    /// Whether the card shows that work is under way.
    let isWorking: Bool

    /// Whether the person can hide the sidebar card while the update is in
    /// this phase: one that waits on nothing they must answer and has no
    /// Dismiss of its own.
    let isHideable: Bool

    /// The card's actions for an update in this phase, before hiding.
    private let offeredCardActions: CardOffer

    /// The update window's buttons for an update in this phase, or nil where
    /// the window shows none at all.
    private let offeredWindowButtons: WindowOffer

    var id: String { name }

    // MARK: - Initializers

    private init(
        step: UpdateStep, statusLabel: LocalizedStringResource,
        informationOnlyStatusLabel: LocalizedStringResource? = nil, isTitledByUpdate: Bool = false,
        showsMessage: Bool = true,
        isTransferring: Bool = false, isWorking: Bool = false, isHideable: Bool = false,
        cardActions: @escaping CardOffer = { _ in [] },
        windowButtons: @escaping WindowOffer = { _ in nil }
    ) {
        self.step = step
        self.isTitledByUpdate = isTitledByUpdate
        self.statusLabel = statusLabel
        self.informationOnlyStatusLabel = informationOnlyStatusLabel
        self.showsMessage = showsMessage
        self.isTransferring = isTransferring
        self.isWorking = isWorking
        self.isHideable = isHideable
        offeredCardActions = cardActions
        offeredWindowButtons = windowButtons
    }

    // MARK: - Actions - Offers

    /// What the sidebar card offers for `snapshot`, an update in this phase.
    func cardActions(for snapshot: BrowserSoftwareUpdateWidgetSnapshot) -> Set<BrowserSidebarWidgetAction> {
        var actions = offeredCardActions(snapshot)
        if isHideable { actions.insert(.hideSoftwareUpdate) }
        return actions
    }

    /// The update window's buttons for `snapshot`, an update in this phase,
    /// or nil where the window shows none at all.
    func windowButtons(for snapshot: BrowserSoftwareUpdateWidgetSnapshot) -> WindowButtons? {
        offeredWindowButtons(snapshot)
    }

    // MARK: - Actions - Identity

    static func == (lhs: BrowserSoftwareUpdatePhase, rhs: BrowserSoftwareUpdatePhase) -> Bool {
        lhs.name == rhs.name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
    }
}
