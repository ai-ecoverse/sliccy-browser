#if CREST_CHROMIUM_HOST
    import AppKit

    /// Holds the engine's view of a side panel in the panel's card.
    @MainActor
    final class ChromiumSidePanelView: NSView {
        // MARK: - Variables

        private let engineView: NSView

        // MARK: - Initializers

        init(_ engineView: NSView) {
            self.engineView = engineView
            super.init(frame: engineView.frame)
            engineView.autoresizingMask = []
            addSubview(engineView)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        // MARK: - Actions - Layout

        override func resizeSubviews(withOldSize oldSize: NSSize) {
            lay(engineView, over: bounds)
        }
    }
#endif
