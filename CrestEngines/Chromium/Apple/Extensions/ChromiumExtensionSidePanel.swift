#if CREST_CHROMIUM_HOST
    import AppKit
    import SwiftUI

    /// What an extension action's menu can do with the extension's side panel.
    struct ChromiumExtensionSidePanelOffer {
        /// Whether the window showed the panel as the menu opened.
        let isShowing: Bool
        let open: @MainActor () -> Void
        let close: @MainActor () -> Void
    }

    extension BrowserExtensionSidePanelHost {
        // MARK: - Static Variables

        /// How long to keep asking while the extension finishes enabling its panel.
        private static let enablementRetryDelays: [Duration] = [
            .milliseconds(100), .milliseconds(250), .milliseconds(600),
        ]

        // MARK: - Actions - Requests

        /// What the extension action's context menu should offer, or `nil`
        /// when this extension has no side panel entry for `page`'s own tab.
        ///
        /// The panel document belongs to the engine and the card to `host`, so the
        /// engine's own dismissal only drops the card and a dismissal from the card
        /// only releases the document.
        static func menuOffer(
            _ action: BrowserExtensionActionPresentation,
            page: ChromiumNativePage,
            host: BrowserExtensionSidePanelHost?
        ) -> ChromiumExtensionSidePanelOffer? {
            guard let host else { return nil }
            let isShowing = host.panel(on: page.pageID)?.id == action.id
            guard isShowing || page.sidePanelScope(action.id) != .unavailable else { return nil }
            return ChromiumExtensionSidePanelOffer(
                isShowing: isShowing,
                open: { [weak host, weak page] in
                    guard let host, let page, host.panel(on: page.pageID)?.id != action.id else { return }
                    present(action.id, title: action.displayName, icon: action.icon, page: page, host: host)
                },
                close: { [weak host, weak page] in
                    guard let host, let page, host.panel(on: page.pageID)?.id == action.id else { return }
                    host.close(on: page.pageID)
                })
        }

        /// Applies a request the engine made for `page`'s own tab.
        static func route(
            _ request: SidePanelRequest,
            extensionID: String,
            page: ChromiumNativePage,
            host: BrowserExtensionSidePanelHost
        ) {
            request.take(through: ChromiumSidePanelRoute(extensionID: extensionID, page: page, host: host))
        }

        static func present(
            _ extensionID: String,
            title: String,
            icon: NSImage?,
            page: ChromiumNativePage,
            host: BrowserExtensionSidePanelHost,
            attempt: Int = 0
        ) {
            let pageID = page.pageID
            let view = page.openSidePanel(extensionID) { [weak host] in
                MainActor.assumeIsolated { host?.dismiss(extensionID, from: pageID) }
            }
            guard let view else {
                // An extension may enable its panel for the tab in the same turn it
                // asks to open it, and the engine can receive the open first.
                if attempt < enablementRetryDelays.count {
                    let delay = enablementRetryDelays[attempt]
                    Task { @MainActor [weak page, weak host] in
                        try? await Task.sleep(for: delay)
                        guard let page, let host, host.panel(on: pageID)?.id != extensionID else { return }
                        present(extensionID, title: title, icon: icon, page: page, host: host, attempt: attempt + 1)
                    }
                    return
                }
                ChromiumComposition.showNativeNotice(
                    String(localized: SidebarChromeLabel.sidePanelUnavailable.text),
                    icon: "sidebar.right")
                return
            }
            // The engine has replaced any panel the tab had, whichever window
            // last showed it.
            BrowserExtensionSidePanelHosts.release(pageID)
            host.present(
                BrowserExtensionSidePanelHost.Panel(
                    id: extensionID, pageID: pageID, title: title, icon: icon, view: ChromiumSidePanelView(view),
                    close: { [weak page] in page?.closeSidePanel() },
                    follows: { [weak page] other in page?.sharesSidePanel(extensionID, with: other) ?? false }))
        }
    }
#endif
