import AppKit
import SwiftUI

/// Shows a tooltip in Crest's own bubble, with each key in a box, which the
/// system's tooltip can't draw. It comes and goes as the system's does.
struct CrestPlatformCommandTooltip: ViewModifier {
    // MARK: - Variables

    let tooltip: CrestTooltip
    /// The command whose keys the tooltip shows, or nil when it shows none.
    let command: BrowserCommand?

    @Environment(\.locale) private var locale
    @State private var isHovering = false

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        let hint = tooltip.spokenHint(locale: locale)
        content
            .background {
                // Only the control under the pointer brings a view of its own.
                if isHovering { CrestTooltipAnchor(tooltip: tooltip, command: command, locale: locale) }
            }
            .onHover { isHovering = $0 }
            .accessibilityHint(Text(verbatim: hint), isEnabled: !hint.isEmpty)
    }
}

/// Stands behind a control while the pointer is on it, so the tooltip knows
/// the control's place and window, and leaves when the control does.
private struct CrestTooltipAnchor: NSViewRepresentable {
    let tooltip: CrestTooltip
    let command: BrowserCommand?
    let locale: Locale

    func makeNSView(context: Context) -> CrestTooltipAnchorView {
        CrestTooltipAnchorView(tooltip: tooltip, locale: locale)
    }

    func updateNSView(_ view: CrestTooltipAnchorView, context: Context) {
        view.tooltip = tooltip
        view.keysRun = { [command, commands = context.environment.browserWindowCommands] in
            guard let command, let commands else { return true }
            return commands.keysRun(command)
        }
        view.locale = locale
        view.crowd = context.environment.tooltipCrowd
    }

    static func dismantleNSView(_ view: CrestTooltipAnchorView, coordinator: ()) {
        CrestTooltipPresenter.shared.leave(view)
    }
}

@MainActor
final class CrestTooltipAnchorView: NSView {
    // MARK: - Variables

    /// What the tooltip says, read as it shows, so a control that changed
    /// while the pointer rested on it is named as it is.
    var tooltip: CrestTooltip
    var locale: Locale
    /// The controls the tooltip opens past with this one, if it stands among
    /// any.
    var crowd: CrestTooltipCrowd?
    /// Whether the keys the tooltip shows would do what the control does,
    /// asked as it shows, since the palette, a Peek or the sidebar's selection
    /// can take them in the meantime.
    var keysRun: @MainActor () -> Bool = { true }

    /// What the tooltip says now.
    var shownTooltip: CrestTooltip {
        keysRun() ? tooltip : CrestTooltip(title: tooltip.title, reason: tooltip.reason, caps: [])
    }

    /// The view SwiftUI draws the control in, with everything over it there.
    private var host: NSView? {
        sequence(first: self as NSView, next: \.superview).first { $0 is any CrestSwiftUIHost }
    }

    /// Whether the pointer is on the control with nothing of another view in
    /// front of it, such as a panel over the sidebar. SwiftUI answers for what
    /// it draws over the control itself.
    var isUnderPointer: Bool {
        guard let window, let content = window.contentView, let host else { return false }
        let pointer = window.mouseLocationOutsideOfEventStream
        guard bounds.contains(convert(pointer, from: nil)) else { return false }
        let point = content.superview?.convert(pointer, from: nil) ?? pointer
        return content.hitTest(point)?.isDescendant(of: host) == true
    }

    // MARK: - Initializers

    init(tooltip: CrestTooltip, locale: Locale) {
        self.tooltip = tooltip
        self.locale = locale
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - View

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            CrestTooltipPresenter.shared.leave(self)
        } else {
            CrestTooltipPresenter.shared.enter(self)
        }
    }
}

/// Any view SwiftUI draws in, whatever it draws.
@MainActor
private protocol CrestSwiftUIHost: NSView {}

extension NSHostingView: CrestSwiftUIHost {}
