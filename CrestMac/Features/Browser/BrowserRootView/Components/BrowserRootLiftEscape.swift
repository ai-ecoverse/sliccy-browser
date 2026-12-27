import AppKit
import SwiftUI

/// Puts back what the person carries on Escape, wherever in the window it was
/// picked up: a sidebar's list, a bar or a rail.
struct BrowserRootLiftEscape: ViewModifier {
    // MARK: - Variables

    let model: BrowserRootModel

    @State private var keys = LiftKeys()

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        content
            .onChange(of: model.sidebarInteraction.sidebarReorderState.hasLiftInFlight) { _, isCarrying in
                guard isCarrying else { return keys.stop() }
                keys.watch { [model] in
                    model.sidebarInteraction.cancel()
                    model.browser.tabMultiSelection.clear()
                }
            }
            .onDisappear { keys.stop() }
    }
}

/// Hears Escape for as long as something is carried.
@MainActor
private final class LiftKeys {
    // MARK: - Variables

    private var monitor: Any?

    // MARK: - Actions - Keys

    func watch(_ putBack: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard BrowserShortcutHardwareKeyCode(rawValue: event.keyCode) == .escape else { return event }
            MainActor.assumeIsolated(putBack)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
