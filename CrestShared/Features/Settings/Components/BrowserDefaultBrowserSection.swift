import SwiftUI

/// Whether Crest is the default browser, and the platform's way to make it
/// so, checked again on request. General settings and setup's last step both
/// show it, setup under its page's heading.
struct BrowserDefaultBrowserSection<Header: View>: View {
    // MARK: - Variables

    private let header: Header
    @State private var defaultBrowser = BrowserDefaultBrowserController()
    @State private var isCheckingDefaultBrowser = true

    // MARK: - Initializers

    init(@ViewBuilder header: () -> Header) {
        self.header = header()
    }

    // MARK: - Actions - Drawing

    var body: some View {
        Section {
            // The Mac keeps the status and its action on one line; a phone's
            // row is too narrow, so the action takes a row of its own there.
            #if os(macOS)
                LabeledContent {
                    HStack(spacing: CrestSpacing.small) {
                        status
                        actions
                        checkAgainButton
                    }
                } label: {
                    Text(DefaultBrowserLabel.defaultBrowser.text)
                }
            #else
                HStack(spacing: CrestSpacing.small) {
                    Text(DefaultBrowserLabel.defaultBrowser.text)
                    Spacer(minLength: CrestSpacing.small)
                    status
                    checkAgainButton
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                actions
            #endif
        } header: {
            header
        } footer: {
            if let message = defaultBrowser.message {
                Text(message).crestFormFootnote()
            }
        }
        .task {
            guard defaultBrowser.reading == .unchecked else {
                isCheckingDefaultBrowser = false
                return
            }
            await refreshStatus()
        }
    }

    @ViewBuilder
    private var status: some View {
        if isCheckingDefaultBrowser {
            HStack(spacing: CrestSpacing.small) {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
                Text(DefaultBrowserLabel.checking.text)
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("default-browser-status")
        } else {
            Label(
                statusTitle,
                systemImage: defaultBrowser.reading.symbol
            )
            .foregroundStyle(CrestStatusTone(defaultBrowser.reading.tone)?.color ?? .secondary)
            .accessibilityIdentifier("default-browser-status")
        }
    }

    /// The reading as the row says it: the app's own name where it opens
    /// links, which a build under another name names itself by, else the
    /// reading's title.
    private var statusTitle: String {
        defaultBrowser.reading == .isDefault ? ProductIdentity.name : String(localized: defaultBrowser.reading.title)
    }

    private var checkAgainButton: some View {
        Button {
            Task { await refreshStatus() }
        } label: {
            Image(systemName: "arrow.clockwise")
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(Text(DefaultBrowserLabel.checkAgain.text))
        .accessibilityLabel(Text(DefaultBrowserLabel.checkAgain.text))
        .disabled(isCheckingDefaultBrowser || defaultBrowser.isWorking)
        .accessibilityIdentifier("check-default-browser-status")
    }

    @ViewBuilder
    private var actions: some View {
        if let request = defaultBrowser.request {
            Button(request.title) {
                request.visit(with: defaultBrowser)
            }
            .disabled(request == .direct && defaultBrowser.isWorking)
            .accessibilityIdentifier(request.accessibilityIdentifier)
        }
    }

    // MARK: - Mutators

    @MainActor
    private func refreshStatus() async {
        isCheckingDefaultBrowser = true
        defer { isCheckingDefaultBrowser = false }
        await Task.yield()
        guard !Task.isCancelled else { return }
        defaultBrowser.refreshStatus()
    }
}

extension BrowserDefaultBrowserSection where Header == EmptyView {
    init() {
        self.init { EmptyView() }
    }
}
