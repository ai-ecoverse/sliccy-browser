#if CREST_CHROMIUM_HOST
    import AppKit
    import Carbon.HIToolbox
    import ObjectiveC

    /// Crest's application exists before Chromium loads. It implements the
    /// event scope Chromium's AppKit pump requires, without linking that pump.
    @MainActor
    final class ChromiumApplication: NSApplication, CrestEngineApplicationHosting {
        // MARK: - Static Variables

        private static let jisInputKeyCodes: Set<UInt16> = [UInt16(kVK_JIS_Eisu), UInt16(kVK_JIS_Kana)]
        /// Chromium's own input views. First read once an engine is attached, so
        /// its framework has loaded and the names resolve.
        private static let chromiumInputResponderClasses: [AnyClass] =
            ["RenderWidgetHostViewCocoa", "BridgedContentView"].compactMap(NSClassFromString)

        // MARK: - Variables

        private var handlingSendEvent = false
        private var engineEvents: (any CrestEngineApplicationEvents)?

        // MARK: - Actions - Events

        override func conforms(to aProtocol: Protocol) -> Bool {
            let name = NSStringFromProtocol(aProtocol)
            return name == "CrAppProtocol" || name == "CrAppControlProtocol" || name == "NativeEventProcessor"
                || super.conforms(to: aProtocol)
        }

        @objc func isHandlingSendEvent() -> Bool { handlingSendEvent }
        @objc func setHandlingSendEvent(_ handling: Bool) { handlingSendEvent = handling }

        func attach(_ events: any CrestEngineApplicationEvents) { engineEvents = events }

        @objc func addNativeEventProcessorObserver(_ observer: UnsafeMutableRawPointer) {
            engineEvents?.add(observer: observer)
        }

        @objc func removeNativeEventProcessorObserver(_ observer: UnsafeMutableRawPointer) {
            engineEvents?.remove(observer: observer)
        }

        override func sendEvent(_ event: NSEvent) {
            let previous = handlingSendEvent
            handlingSendEvent = true
            defer { handlingSendEvent = previous }
            if let engineEvents, !Self.isJISKeyOutsideChromium(event, responder: keyWindow?.firstResponder) {
                engineEvents.processEvent(event) { self.forward(event) }
            } else {
                forward(event)
            }
        }

        private func forward(_ event: NSEvent) { super.sendEvent(event) }

        /// Chromium's application event adapter diverts JIS Eisu and Kana key-down
        /// events straight to `keyWindow.sendEvent(_:)` so web pages still see
        /// them, relying on Chromium's own views to switch the input source.
        /// Native AppKit responders and WebKit views rely on
        /// `[NSApplication sendEvent:]` instead; bypassing it prevents input-source
        /// switching and lets `NSTextView` insert `U+0010` from the unconsumed
        /// event.
        private static func isJISKeyOutsideChromium(_ event: NSEvent, responder: NSResponder?) -> Bool {
            event.type == .keyDown && jisInputKeyCodes.contains(event.keyCode) && !isChromiumInputResponder(responder)
        }

        private static func isChromiumInputResponder(_ responder: NSResponder?) -> Bool {
            guard let responder else { return false }
            return chromiumInputResponderClasses.contains { responder.isKind(of: $0) }
        }

        // MARK: - Actions - Accessibility

        override func observeValue(
            forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
            context: UnsafeMutableRawPointer?
        ) {
            let enabled = (change?[.newKey] as? NSNumber)?.boolValue ?? false
            let address = context.map(UInt.init(bitPattern:)) ?? 0
            let handled = MainActor.assumeIsolated {
                engineEvents?.observeKey(
                    keyPath, value: NSNumber(value: enabled), context: UnsafeMutableRawPointer(bitPattern: address))
                    == true
            }
            if handled { return }
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
        }

        override func accessibilityRole() -> NSAccessibility.Role? {
            engineEvents?.prepareAccessibility()
            return super.accessibilityRole()
        }

        override func accessibilitySetValue(_ value: Any?, forAttribute attribute: NSAccessibility.Attribute) {
            if attribute.rawValue == "AXEnhancedUserInterface" {
                let enabled = (value as? NSNumber)?.boolValue ?? false
                if Thread.isMainThread {
                    MainActor.assumeIsolated { engineEvents?.setEnhancedAccessibility(enabled) }
                } else {
                    Task { @MainActor [weak self] in self?.engineEvents?.setEnhancedAccessibility(enabled) }
                }
            }
            super.accessibilitySetValue(value, forAttribute: attribute)
        }

        override var accessibilityFocusedUIElement: Any? {
            // AppKit invokes this legacy NSObject hook on the application
            // thread. Its Objective-C result stays on that same stack.
            nonisolated(unsafe) var focused: Any?
            MainActor.assumeIsolated { focused = engineEvents?.focusedAccessibilityElement() }
            return focused ?? super.accessibilityFocusedUIElement
        }

        // MARK: - Actions - Quit

        /// Once Chromium runs, the shell holds the quit until it may finish it.
        /// With nothing to hold, as once the shell finished one, Chromium is
        /// asked to quit again, so a quit always reaches it.
        override func terminate(_ sender: Any?) {
            guard ChromiumComposition.engineHost != nil else {
                super.terminate(sender)
                return
            }
            if !ChromiumComposition.deferQuit() { ChromiumComposition.finishQuit() }
        }

        /// Chromium asks before it quits over a download it still runs, such
        /// as one that began after the person answered Crest's question or one
        /// it had not stopped in time. The question is answered with its second
        /// button, which quits, and never shows: its first keeps the process,
        /// with every page already gone.
        override func runModal(for window: NSWindow) -> NSApplication.ModalResponse {
            ChromiumComposition.isFinishingQuit ? .alertSecondButtonReturn : super.runModal(for: window)
        }
    }
#endif
