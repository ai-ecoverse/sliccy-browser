import SwiftUI

/// The Close button at a tab chip's end, `size` across. Its tooltip takes the
/// place of the chip's own while the pointer is on it.
struct BrowserLayoutChipClose: View {
    // MARK: - Variables

    let size: CGFloat
    /// Whether it closes the tab the window shows, as Close Tab's keys do.
    let closesShownTab: Bool
    /// Whether the pointer is on the button.
    @Binding var isHovering: Bool
    let close: () -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        Button(String(localized: "Close Tab"), systemImage: "xmark", action: close)
            .labelStyle(.iconOnly)
            .buttonStyle(CrestChromeButtonStyle(controlSize: CGSize(width: size, height: size)))
            .font(.system(size: size / 2, weight: .bold))
            .commandHelp(closesShownTab ? .closeTabOrWindow : nil, titled: String(localized: "Close Tab"))
            .onHover { isHovering = $0 }
            .onDisappear { isHovering = false }
    }
}
