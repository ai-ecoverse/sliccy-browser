import SwiftUI

struct BrowserSpaceDeletionSection: View {
    let browser: BrowserStore
    let spaceID: UUID
    let dataDeleter: any BrowserSpaceDataDeleting

    @State private var isConfirmingDeletion = false
    /// Why deleting each Space failed. The section stays while the person
    /// picks another Space, which has no part in it.
    @State private var failures: [UUID: String] = [:]
    @State private var successorID: UUID?

    var body: some View {
        let plan = BrowserSpaceDeletionPlan(BrowserSpaceDeletionRequest(spaceID: spaceID), in: browser)
        let isDeleting = browser.family.isActivelyDeletingSpace(spaceID)
        Section {
            // A primary that leads Sub-Spaces names the one that takes its group over.
            if let plan, !plan.asked.successors.isEmpty {
                Picker("Keeps the Group", selection: successor(in: plan)) {
                    ForEach(plan.asked.successors, id: \.spaceID) { successor in
                        Text(successor.name).tag(Optional(successor.spaceID))
                    }
                }
                .accessibilityIdentifier("space-deletion-successor")
            }

            Button(
                isDeleting ? "Deleting Space…" : "Delete “\(spaceName)”…",
                role: .destructive
            ) {
                isConfirmingDeletion = true
            }
            .disabled(isDeleting || browser.spaceModels.count <= 1)
            .accessibilityIdentifier("delete-selected-space")

            if isDeleting {
                HStack(spacing: CrestSpacing.small) {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                    Text("Removing private browser data…")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("space-deletion-progress")
            }

            if let errorMessage = failures[spaceID] {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(CrestColor.danger)
                    .accessibilityIdentifier("space-deletion-error")
            }

        } footer: {
            Text(disclosure(plan))
                .crestFormFootnote()
                .accessibilityIdentifier("space-deletion-disclosure")
        }
        .alert(
            plan?.asked.question.title ?? "",
            isPresented: $isConfirmingDeletion,
            presenting: plan
        ) { plan in
            Button(plan.asked.question.confirmTitle, role: .destructive) {
                deleteSpace(plan)
            }
            .accessibilityIdentifier("confirm-delete-space")

            Button("Cancel", role: .cancel) {}
        } message: { plan in
            Text(plan.asked.question.message)
        }
    }

    private var spaceName: String {
        browser.spaceModel(spaceID)?.settings.name ?? "Space"
    }

    /// The Sub-Space chosen to take the group over, the first until one is.
    private func successor(in plan: BrowserSpaceDeletionPlan) -> Binding<UUID?> {
        Binding(
            get: {
                successorID.flatMap { id in plan.asked.successors.contains { $0.spaceID == id } ? id : nil }
                    ?? plan.asked.successors.first?.spaceID
            },
            set: { successorID = $0 })
    }

    private func disclosure(_ plan: BrowserSpaceDeletionPlan?) -> String {
        if browser.spaceModels.count <= 1 {
            return String(localized: "Crest needs at least one Space.")
        }
        guard let space = browser.spaceModel(spaceID) else { return "" }
        if browser.isSubSpace(space) {
            return String(
                localized: "Deletes this Sub-Space’s tabs. Its group keeps its sign-ins, history and passwords.")
        }
        if plan?.asked.successors.isEmpty == false {
            return String(
                localized: """
                    Deletes this Space’s tabs. The Space chosen above keeps its group’s sign-ins, history and \
                    passwords.
                    """)
        }
        return String(localized: "Deletes everything in this Space except downloaded files.")
    }

    private func deleteSpace(_ plan: BrowserSpaceDeletionPlan) {
        let spaceID = plan.request.spaceID
        failures[spaceID] = nil
        let chosen = successor(in: plan).wrappedValue
        Task { @MainActor in
            do {
                try await plan.run(in: browser, successor: chosen, dataDeleter: dataDeleter)
            } catch {
                failures[spaceID] = String(
                    localized: "\(error.localizedDescription) The Space was kept so you can try again.")
            }
        }
    }
}
