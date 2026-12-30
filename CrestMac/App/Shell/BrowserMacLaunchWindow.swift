import AppKit
import SwiftUI

/// The window a launch that has not finished shows instead of the browser,
/// with a menu bar that can only quit: that the library is being prepared, or
/// recovery when it could not open. Restoring the session there continues into
/// the normal launch.
@MainActor
final class BrowserMacLaunchWindow {
    // MARK: - Types

    /// What the launch waits for, telling the window each time that changes.
    private struct Content: View {
        let launch: BrowserApplicationLaunch<BrowserMacApplication>
        let failed: @MainActor (Bool) -> Void

        var body: some View {
            Group {
                if launch.failure != nil {
                    BrowserSessionRecoveryView(launch: launch)
                } else {
                    BrowserLibraryPreparationView()
                }
            }
            .onChange(of: launch.failure != nil) { _, hasFailed in failed(hasFailed) }
        }
    }

    // MARK: - Static Variables

    private static let preparationSize = NSSize(width: 340, height: 140)
    private static let recoverySize = NSSize(width: 580, height: 380)

    // MARK: - Variables

    private let window: NSWindow
    /// Quits on Command-Q even while the engine's own views would take the
    /// key equivalent first.
    private var keyMonitor: Any?

    // MARK: - Initializers

    /// Shows where `launch` is, taking focus only when it `activates`.
    init(launch: BrowserApplicationLaunch<BrowserMacApplication>, activates: Bool) {
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.preparationSize),
            styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        // The browser is on screen when this goes, so it goes at once.
        window.animationBehavior = .none
        window.contentView = NSHostingView(
            rootView: Content(launch: launch) { [weak self] in self?.present(recovery: $0) })
        let menu = NSMenu()
        let item = NSMenuItem()
        let applicationMenu = NSMenu(title: ProductIdentity.name)
        let quit = NSMenuItem(
            title: String(localized: "Quit Crest"), action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        quit.target = NSApp
        applicationMenu.addItem(quit)
        item.submenu = applicationMenu
        menu.addItem(item)
        NSApp.mainMenu = menu
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard BrowserShortcut(event: event) == BrowserShortcut(key: .character("q"), modifiers: .command)
            else { return event }
            NSApp.terminate(nil)
            return nil
        }
        present(recovery: launch.failure != nil)
        guard activates else {
            window.orderFront(nil)
            return
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Actions - Presenting

    /// Fits the window to recovery, or to the library being prepared, which
    /// nothing but quitting ends early.
    private func present(recovery: Bool) {
        window.title = recovery ? String(localized: "Crest Recovery") : ProductIdentity.name
        window.styleMask = recovery ? [.titled, .closable, .miniaturizable] : [.titled, .miniaturizable]
        window.setContentSize(recovery ? Self.recoverySize : Self.preparationSize)
        window.center()
    }

    // MARK: - Actions - Closing

    /// The launch succeeded: the window goes, and the shell's menus replace
    /// its own.
    func close() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        window.close()
    }
}
