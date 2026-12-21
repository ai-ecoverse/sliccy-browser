import AppIntents

/// Runs a tool the page in a tab offers through WebMCP, and returns what it
/// answered as text. A tool the page says only reads runs unasked, as does
/// every tool of a pinned tab while it shows its own site; any other tool
/// runs once the person allows it, which Crest asks once for that tool on
/// that site.
struct RunPageToolIntent: AppIntent {
    // MARK: - Static Variables

    static let title: LocalizedStringResource = "Run Page Tool"
    static let description = IntentDescription(
        "Runs a tool the page in a Crest tab offers, and returns what it answered.", categoryName: "Page Tools")

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$tool) in \(\.$tab)") {
            \.$arguments
        }
    }

    // MARK: - Variables

    @Parameter(title: "Tab") var tab: BrowserTabEntity
    @Parameter(title: "Tool") var tool: BrowserPageToolEntity
    @Parameter(
        title: "Arguments", description: "A JSON object of the arguments the tool takes.",
        inputOptions: String.IntentInputOptions(
            keyboardType: .asciiCapable, capitalizationType: .none, multiline: true, autocorrect: false,
            smartQuotes: false, smartDashes: false))
    var arguments: String?

    @Dependency private var automation: BrowserMacAutomation

    // MARK: - Actions - Performing

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let result = try await automation.agents().runAutomationTool(
            named: tool.id, in: tab.id, arguments: arguments ?? ""
        ) { tool, origin in
            await allows(tool.title.flatMap { $0.isEmpty ? nil : $0 } ?? tool.name, on: origin)
        }
        let text = result.content.compactMap(\.text).joined(separator: "\n")
        if result.isError { throw BrowserAgentFailure(text) }
        return .result(value: text)
    }

    /// Asks the person whether shortcuts may run the tool `name` on `origin`
    /// from now on.
    @MainActor
    private func allows(_ name: String, on origin: SiteOrigin) async -> Bool {
        do {
            try await requestConfirmation(
                actionName: .run,
                dialog: IntentDialog(
                    "Allow shortcuts to use “\(name)” on \(origin.host)? Crest won’t ask again for this tool on this site."
                ))
            return true
        } catch {
            return false
        }
    }
}
