import SwiftUI

struct BrowserSettingsOptionLabel: MenuIconDrawing {
    // MARK: - Variables

    let title: String
    let browser: BrowserStore?
    let option: SettingsOption

    // MARK: - Actions - Drawing

    func folderMenuIcon(_ value: FolderMenuIcon) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: value.symbol).foregroundStyle(value.tint.color)
        }
    }

    func spaceCrestMenuIcon(_ value: SpaceCrestMenuIcon) -> some View {
        let choice = BrowserSettingsSpaceChoice()
        option.select.perform(on: choice)
        let identity =
            choice.spaceID.flatMap { browser?.spaceModel($0)?.identity }
            ?? BrowserSpaceIdentity(crest: value, name: title)
        return BrowserSpaceIdentityLabel(
            identity: identity, title: title,
            iconSize: CrestSpaceChipMetrics.menuIconSize
        )
    }

    func symbolMenuIcon(_ value: SymbolMenuIcon) -> some View {
        Label(title, systemImage: value.symbol)
    }

    func tintedSymbolMenuIcon(_ value: TintedSymbolMenuIcon) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: value.symbol).foregroundStyle(value.tint.color)
        }
    }
}

/// The Space an option names, so the native menu can draw its lock adornment.
@MainActor
private final class BrowserSettingsSpaceChoice: SettingsCommitPerformer {
    // MARK: - Variables

    private(set) var spaceID: UUID?

    // MARK: - Actions - Reading

    func settingsConfirmedCommit(_ value: SettingsConfirmedCommit) {}

    func settingsImmediateCommit(_ value: SettingsImmediateCommit) {
        spaceID = (value.intent as? any SettingsSpaceChoosing)?.chosenSpaceID
    }

    func settingsSequenceCommit(_ value: SettingsSequenceCommit) {}
}

private protocol SettingsSpaceChoosing {
    var chosenSpaceID: UUID? { get }
}

extension SetDefaultSpace: SettingsSpaceChoosing {
    fileprivate var chosenSpaceID: UUID? { spaceID }
}

extension ChooseExternalLinkDestination: SettingsSpaceChoosing {
    fileprivate var chosenSpaceID: UUID? { spaceID }
}
