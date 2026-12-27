import SwiftUI

/// Draws the button of a command that stands in a layout, one method per way
/// the core says a button draws, so a way the core adds fails to compile
/// until the Mac draws it.
@MainActor protocol BrowserLayoutCommandDrawing {
    associatedtype PlainButton: View
    associatedtype HistoryStepButton: View
    associatedtype ReloadButton: View
    associatedtype SiteControlsButton: View
    associatedtype LibraryButton: View
    associatedtype DownloadsButton: View
    associatedtype ExtensionsButton: View

    func plain(_ command: BrowserCommand) -> PlainButton
    func historyStep(_ command: BrowserCommand) -> HistoryStepButton
    func reload(_ command: BrowserCommand) -> ReloadButton
    func siteControls(_ command: BrowserCommand) -> SiteControlsButton
    func library(_ command: BrowserCommand) -> LibraryButton
    func downloads(_ command: BrowserCommand) -> DownloadsButton
    func extensions(_ command: BrowserCommand) -> ExtensionsButton
}

extension BrowserCommand {
    /// The button `drawer` draws for the command, or nothing for one that
    /// never stands in a layout.
    @MainActor @ViewBuilder func drawn<Drawer: BrowserLayoutCommandDrawing>(by drawer: Drawer) -> some View {
        if let button {
            switch BrowserLayoutButtonView(button.view) {
            case .plain: drawer.plain(self)
            case .historyStep: drawer.historyStep(self)
            case .reload: drawer.reload(self)
            case .siteControls: drawer.siteControls(self)
            case .library: drawer.library(self)
            case .downloads: drawer.downloads(self)
            case .extensions: drawer.extensions(self)
            }
        }
    }
}
