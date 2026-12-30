import SwiftUI

/// What a person changes of the tab, folder or split a chip of the tab
/// strip stands for: its name, its icon and, for a folder or a split, its
/// color. The core makes each change, for the Space and profile the chip was
/// drawn for.
@MainActor
struct BrowserLayoutChipEdits {
    // MARK: - Types

    /// One thing a chip's menu changes.
    enum Field {
        case name
        case icon
        case color
    }

    /// A color to choose, and how to go back to none where one may.
    struct Coloring {
        let title: LocalizedStringKey
        let color: Binding<BrandColor>
        /// Goes back to no color of its own, where it wears one.
        var reset: (() -> Void)?
        var resetTitle: LocalizedStringKey?
    }

    // MARK: - Variables

    let namePrompt: LocalizedStringKey
    let name: String
    let rename: (String) -> Void
    /// The icon picker, presented while the binding is true.
    let icon: (Binding<Bool>) -> BrowserIconCustomizationPresentation
    let coloring: Coloring?

    // MARK: - Actions - Making

    static func tab(_ tab: TabStateModel, in space: SpaceModel, of browser: BrowserStore) -> Self {
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        return Self(
            namePrompt: "Tab Name", name: tab.shownTitle,
            rename: { browser.setTabCustomTitle($0, for: tab.id, matching: assignment) },
            icon: { isPresented in
                BrowserIconCustomizationPresentation(
                    isPresented: isPresented, title: "Tab Icon", currentEmoji: tab.emojiIcon,
                    showsReset: !tab.iconMode.followsPage, resetTitle: "Use Website Icon",
                    setEmoji: { browser.setTabEmojiIcon($0, for: tab.id, matching: assignment) },
                    reset: { browser.clearTabIcon(for: tab.id, matching: assignment) })
            },
            coloring: nil)
    }

    static func folder(_ folder: FolderStateModel, in space: SpaceModel, of browser: BrowserStore) -> Self {
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let setSymbol = { (symbol: String) in
            _ = browser.setFolderSymbol(folder.id, matching: assignment, symbol: symbol)
        }
        return Self(
            namePrompt: folder.kind.namePrompt, name: folder.title,
            rename: { browser.renameFolder(folder.id, matching: assignment, title: $0) },
            icon: { isPresented in
                let emoji = BrowserIconSymbol.emoji(from: folder.displaySymbol)
                return BrowserIconCustomizationPresentation(
                    isPresented: isPresented, title: "Folder Icon", currentEmoji: emoji,
                    currentSystemSymbol: emoji == nil ? folder.displaySymbol : nil,
                    showsReset: BrowserFolderArtwork.customGlyph(for: folder.displaySymbol) != nil,
                    resetTitle: "Use Folder Icon",
                    setEmoji: { setSymbol(BrowserIconSymbol.symbol(forEmoji: $0)) }, setSystemSymbol: setSymbol,
                    reset: { setSymbol("folder") })
            },
            coloring: Coloring(
                title: folder.kind.colorTitle,
                color: Binding(
                    get: { folder.displayColor },
                    set: { browser.setFolderColor(folder.id, matching: assignment, color: $0) })))
    }

    static func split(_ groupID: UUID, in space: SpaceModel, of browser: BrowserStore) -> Self {
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        let choices = space.splitGroups.first { $0.id == groupID } ?? .unchosen(groupID)
        let setTint = { (tint: BrandColor?) in
            _ = browser.setSplitGroupTint(tint, groupID: groupID, matching: assignment)
        }
        let setEmoji = { (emoji: String?) in
            _ = browser.setSplitGroupEmojiIcon(emoji, groupID: groupID, matching: assignment)
        }
        return Self(
            namePrompt: "Split View Name", name: choices.shownTitle,
            rename: { browser.setSplitGroupTitle($0, groupID: groupID, matching: assignment) },
            icon: { isPresented in
                BrowserIconCustomizationPresentation(
                    isPresented: isPresented, title: "Split View Icon", currentEmoji: choices.displayEmojiIcon,
                    showsReset: choices.displayEmojiIcon != nil, resetTitle: "Use Stacked Icons",
                    setEmoji: setEmoji, reset: { setEmoji(nil) })
            },
            coloring: Coloring(
                title: "Split View Color",
                color: Binding(get: { choices.tint ?? .folderDefault }, set: setTint),
                reset: choices.tint == nil ? nil : { setTint(nil) }, resetTitle: "Use Default Color"))
    }
}
