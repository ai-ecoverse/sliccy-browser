import SwiftUI

/// The iPhone and iPad show the control's name in the system's own tooltip,
/// with the keys the menu bar binds after it.
struct CrestPlatformCommandTooltip: ViewModifier {
    // MARK: - Variables

    let tooltip: CrestTooltip
    /// The command whose keys the tooltip shows, or nil when it shows none.
    let command: BrowserCommand?

    @Environment(\.locale) private var locale

    private var text: String {
        guard let command, MobileBrowserCommand.bindsKeys(of: command), !tooltip.caps.isEmpty else {
            return tooltip.title
        }
        return "\(tooltip.title) (\(tooltip.caps.displayString(locale: locale)))"
    }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content.help(Text(verbatim: text))
    }
}
