import Foundation

/// A tool a tab's page offers through WebMCP, as its listing describes it:
/// the registration it runs, its name and what it says it does, the
/// arguments it takes as JSON Schema, and whether it says it only reads.
/// What the page says is its own.
struct BrowserPageTool: Decodable, Sendable {
    // MARK: - Types

    private enum CodingKeys: String, CodingKey {
        case toolID = "toolId"
        case name, title, description, inputSchema, annotations
    }

    private struct Annotations: Decodable {
        let readOnlyHint: Bool?
    }

    // MARK: - Variables

    let toolID: String?
    let name: String
    let title: String?
    let description: String
    let inputSchema: String?
    let isReadOnly: Bool

    /// What the person knows the tool as: its title, or its name without one.
    var shownName: String { title.flatMap { $0.isEmpty ? nil : $0 } ?? name }

    // MARK: - Initializers

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        toolID = try container.decodeIfPresent(String.self, forKey: .toolID)
        name = try container.decode(String.self, forKey: .name)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        inputSchema = try container.decodeIfPresent(DevToolsValue.self, forKey: .inputSchema).map {
            String(decoding: try encoder.encode($0), as: UTF8.self)
        }
        isReadOnly = try container.decodeIfPresent(Annotations.self, forKey: .annotations)?.readOnlyHint ?? false
    }
}
