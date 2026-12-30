import AppKit
import SwiftUI

/// Slides a Space's page across its host at the display's full rate. The
/// render server plays the motion on the host's layer, so SwiftUI lays
/// nothing out while the page moves, as the sidebar's strip does between the
/// tabs and the Library. Every root of the page holds it, so it holds its
/// host weakly.
@MainActor
final class SpacePageSlide {
    // MARK: - Variables

    private weak var host: NSView?
    /// Ends a slide on a press, which AppKit hits where the page lies rather
    /// than where the slide shows it. It listens only while a slide plays.
    private var pressMonitor: Any?
    private var settling: Task<Void, Never>?

    // MARK: - Initializers

    init(host: NSView) {
        self.host = host
    }

    isolated deinit {
        stopListening()
    }

    // MARK: - Actions - Sliding

    /// Shows the page's content `widths` of its width from where it lies,
    /// toward the right for a positive value, past any slide still under way,
    /// and slides it back along `spring`.
    func slide(from widths: CGFloat, along spring: Spring) {
        guard let host, let layer = host.layer else { return }
        layer.glideSublayers(
            from: CGSize(width: widths * host.bounds.width, height: 0), along: spring,
            step: BrowserStagePiece.frameStep(on: host.window?.screen))
        listenForPresses(until: spring.settlingDuration)
    }

    // MARK: - Actions - Presses

    private func listenForPresses(until duration: TimeInterval) {
        settling?.cancel()
        if pressMonitor == nil {
            pressMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                self?.settle(pressedBy: event)
                return event
            }
        }
        settling = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.stopListening()
        }
    }

    /// Ends the slide where the page lies when a press lands on it, so the
    /// press acts on what it shows.
    private func settle(pressedBy event: NSEvent) {
        guard let host, event.window === host.window,
            host.bounds.contains(host.convert(event.locationInWindow, from: nil))
        else { return }
        host.layer?.settleSublayerGlide()
        // The press's own work can hold the window's next frame while the
        // slide plays on, and the page would then jump back to where it
        // stopped. It stops on screen now.
        CATransaction.flush()
        stopListening()
    }

    private func stopListening() {
        settling?.cancel()
        settling = nil
        if let pressMonitor { NSEvent.removeMonitor(pressMonitor) }
        pressMonitor = nil
    }
}

extension EnvironmentValues {
    /// What slides the Space page a view lies on across its host, where a
    /// pager hosts the page.
    @Entry var spacePageSlide: SpacePageSlide? = nil
}
