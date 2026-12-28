import SwiftUI

/// Draws the sections the core publishes inside the platform's native Settings form.
struct BrowserSettingsCorePage: View {
    // MARK: - Variables

    let destination: BrowserSettingsDestination
    let openDestination: (SettingsDestination) -> Void
    let openSpace: ((UUID, SettingsSpaceTab) -> Void)?
    let surfaces: BrowserSettingsSurfaceViews
    let wrapsForm: Bool

    @State private var presenter: BrowserSettingsPagePresenter

    // MARK: - Initializers

    init<Question: Query>(
        destination: BrowserSettingsDestination,
        core: CrestCore,
        question: Question,
        surfaces: BrowserSettingsSurfaceViews,
        openDestination: @escaping (SettingsDestination) -> Void = { _ in },
        openSpace: ((UUID, SettingsSpaceTab) -> Void)? = nil,
        wrapsForm: Bool = true
    ) where Question.Answer == SettingsPageContentAnswer {
        self.destination = destination
        self.surfaces = surfaces
        self.openDestination = openDestination
        self.openSpace = openSpace
        self.wrapsForm = wrapsForm
        _presenter = State(initialValue: BrowserSettingsPagePresenter(core: core, question: question))
    }

    // MARK: - Actions - Drawing

    var body: some View {
        Group {
            if wrapsForm {
                BrowserSettingsPane(destination) { sectionViews }
            } else {
                sectionViews
            }
        }
        .confirmationDialog(
            presenter.confirmation?.title ?? "",
            isPresented: Binding(
                get: { presenter.confirmation != nil },
                set: { if !$0 { presenter.confirmation = nil } }
            ),
            titleVisibility: destination == .search ? .automatic : .visible,
            presenting: presenter.confirmation
        ) { confirmation in
            Button(confirmation.confirmTitle, role: confirmation.isDestructive ? .destructive : nil) {
                presenter.confirm(confirmation)
            }
            Button("Cancel", role: .cancel) {}
        } message: { confirmation in
            Text(confirmation.message)
        }
    }

    private var sectionViews: some View {
        ForEach(presenter.content?.sections ?? [], id: \.section) { section in
            sectionView(section)
                .id(section.section)
        }
    }

    @ViewBuilder
    private func sectionView(_ section: SettingsPageSection) -> some View {
        if let surface = BrowserSettingsSurfaceViews.wholeSection(section.section) {
            surface.drawn(by: surfaces)
        } else {
            Section {
                ForEach(section.rows, id: \.item) { row in
                    BrowserSettingsControlView(
                        row: row, presenter: presenter, surfaces: surfaces,
                        openDestination: openDestination, openSpace: openSpace
                    )
                }
                if section.section == .contentBlockingLevel, let error = surfaces.contentBlockingErrorDescription {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(CrestColor.warning)
                }
            } header: {
                if let title = section.title { Text(title) }
            } footer: {
                if let footer = section.footer {
                    if section.section == .contentBlockingLevel {
                        Text(footer)
                    } else {
                        Text(footer).crestFormFootnote()
                    }
                }
            }
        }
    }
}
