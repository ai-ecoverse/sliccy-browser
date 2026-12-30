import Foundation

/// The update window's buttons for where an update stands, before and after
/// the space between them.
@MainActor
struct BrowserSoftwareUpdateWindowButtons {
    // MARK: - Types

    struct Entry: Identifiable {
        let title: LocalizedStringResource
        /// The page the button opens instead of performing anything.
        var destination: URL?
        var isProminent = false
        /// Whether Return presses the button, where the window lets it.
        var confirms = false
        var perform: @MainActor (BrowserSoftwareUpdateModel) -> Void = { _ in }

        var id: String { title.key }
    }

    // MARK: - Static Variables

    private static let cancel = Self(trailing: [Entry(title: "Cancel") { $0.cancelCurrentOperation() }])
    private static let dismiss = Self(
        trailing: [Entry(title: UpdateCommand.dismiss.title, confirms: true) { $0.acknowledge() }])

    private static let offers: [UpdateStep: @MainActor (BrowserSoftwareUpdateModel) -> Self] = [
        .permission: { _ in
            Self(
                leading: [Entry(title: "Not Now") { $0.chooseAutomaticChecks(false) }],
                trailing: [Entry(title: "Check Automatically", isProminent: true) { $0.chooseAutomaticChecks(true) }])
        },
        .checking: { _ in cancel },
        .available: { model in
            Self(
                leading: [Entry(title: "Skip This Version") { $0.skipUpdate() }],
                trailing: [
                    model.isInformationOnly && model.informationURL != nil
                        ? Entry(title: "View Release", destination: model.informationURL, isProminent: true)
                        : Entry(title: UpdateCommand.install.title, isProminent: true) { $0.installUpdate() }
                ])
        },
        .downloading: { _ in cancel },
        .readyToInstall: { _ in
            Self(trailing: [Entry(title: "Install and Relaunch", isProminent: true) { $0.installAndRelaunchNow() }])
        },
        .installing: { model in
            Self(
                trailing: model.canRetryTermination
                    ? [Entry(title: "Try Quitting Again") { $0.retryApplicationTermination() }] : [])
        },
        .upToDate: { _ in dismiss },
        .failed: { _ in dismiss },
        .installed: { _ in dismiss },
    ]

    // MARK: - Variables

    var leading: [Entry] = []
    var trailing: [Entry] = []

    // MARK: - Initializers

    private init(leading: [Entry] = [], trailing: [Entry] = []) {
        self.leading = leading
        self.trailing = trailing
    }

    /// The buttons for the update `model` presents, or nil where the window
    /// shows none at all.
    init?(of model: BrowserSoftwareUpdateModel) {
        guard let offer = Self.offers[model.phase] else { return nil }
        self = offer(model)
    }
}
