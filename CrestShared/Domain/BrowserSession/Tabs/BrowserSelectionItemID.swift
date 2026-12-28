import Foundation

/// A tab or folder a window's sidebar can select.
enum BrowserSelectionItemID: Codable, Hashable, Sendable {
    case tab(UUID)
    case folder(UUID)

    init(_ row: CarryRowId) { self = row.kind.opensList ? .folder(row.id) : .tab(row.id) }

    var row: CarryRowId {
        switch self {
        case .tab(let id): CarryRowId(kind: .tab, id: id)
        case .folder(let id): CarryRowId(kind: .folder, id: id)
        }
    }

    var tabID: UUID? {
        if case .tab(let id) = self { return id }
        return nil
    }
    var folderID: UUID? {
        if case .folder(let id) = self { return id }
        return nil
    }
}
