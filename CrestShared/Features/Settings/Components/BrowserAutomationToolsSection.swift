import SwiftUI

/// The page tools the person let shortcuts use without asking, each by its
/// name and site, which they can forget so Crest asks again.
struct BrowserAutomationToolsSection: View {
    // MARK: - Variables

    let core: CrestCore
    @State private var failure: String?

    private var tools: [AutomationTool] { core.state.agentPreferences.automationTools }

    // MARK: - Actions - Presentation

    var body: some View {
        Section {
            if tools.isEmpty {
                Text("No page tools yet").foregroundStyle(.secondary)
            }
            ForEach(Array(tools.enumerated()), id: \.offset) { _, tool in
                HStack {
                    VStack(alignment: .leading) {
                        Text(verbatim: tool.name)
                        Text(verbatim: tool.origin.displayName)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button("Forget") { forget(tool) }
                }
            }
            if let failure { Text(failure).foregroundStyle(CrestColor.danger) }
        } header: {
            Text("Page Tools for Shortcuts")
        } footer: {
            CrestFormFootnote(
                "Shortcuts can use a page’s read-only tools, and any tool of a pinned tab’s own site. Crest asks once before a shortcut uses another tool on a site."
            )
        }
    }

    // MARK: - Actions - Preferences

    private func forget(_ tool: AutomationTool) {
        do {
            try core.send(ForgetAutomationTool(tool: tool))
            failure = nil
        } catch { failure = error.explanation }
    }
}
