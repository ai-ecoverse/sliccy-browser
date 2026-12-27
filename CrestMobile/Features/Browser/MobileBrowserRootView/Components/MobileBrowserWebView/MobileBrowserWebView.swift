import SwiftUI
import UIKit

struct MobileBrowserWebView: UIViewRepresentable {
    let page: MobileBrowserPage
    var viewport = MobileBrowserPageViewport.inline
    /// Observes the page's taps and drags without taking them away from WebKit.
    var handleInteraction: (() -> Void)?
    /// An unfocused split card's request to become the focused one.
    ///
    /// A SwiftUI `TapGesture` over web content is unreliable — the page's own
    /// gesture recognizers reach the touch first — so the recognizer is installed
    /// on the host beside the address-focus one, with `cancelsTouchesInView`
    /// false so the page still receives the tap it was given. `nil` outside a
    /// split, where there is no second card to focus.
    var requestFocus: (() -> Void)?
    /// Keeps the page out of VoiceOver's reach, as for a page waiting out of
    /// sight for the address bar's swipe. WebKit's content answers VoiceOver
    /// itself, so SwiftUI's own hiding does not reach it.
    var hidesFromAccessibility = false

    func makeCoordinator() -> MobileBrowserWebViewCoordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MobileBrowserWebHostView {
        let host = MobileBrowserWebHostView()
        host.configureViewport(viewport)
        host.attach(page.webView)
        host.hidesFromAccessibility = hidesFromAccessibility
        if context.coordinator.dismissFocusRecognizer.view == nil {
            host.addGestureRecognizer(
                context.coordinator.dismissFocusRecognizer
            )
            host.addGestureRecognizer(context.coordinator.dragRecognizer)
        }
        context.coordinator.handleInteraction = handleInteraction
        context.coordinator.historySwipe.install(on: host)
        context.coordinator.historySwipe.page = page
        installFocusRecognizerIfNeeded(on: host, coordinator: context.coordinator)
        return host
    }

    func updateUIView(_ host: MobileBrowserWebHostView, context: Context) {
        if host.movesPageAcrossSideToolbar(for: viewport) {
            // The frame is set once inside the animation, so the page hears of
            // one new size and never lays out for the frames between.
            context.animate { host.configureViewport(viewport) }
        } else {
            host.configureViewport(viewport)
        }
        host.attach(page.webView)
        host.hidesFromAccessibility = hidesFromAccessibility
        context.coordinator.handleInteraction = handleInteraction
        context.coordinator.historySwipe.page = page
        installFocusRecognizerIfNeeded(on: host, coordinator: context.coordinator)
    }

    private func installFocusRecognizerIfNeeded(
        on host: MobileBrowserWebHostView,
        coordinator: MobileBrowserWebViewCoordinator
    ) {
        coordinator.requestFocus = requestFocus
        guard requestFocus != nil,
            coordinator.cardFocusRecognizer.view == nil
        else { return }
        host.addGestureRecognizer(coordinator.cardFocusRecognizer)
    }

    static func dismantleUIView(
        _ host: MobileBrowserWebHostView,
        coordinator: MobileBrowserWebViewCoordinator
    ) {
        // The retained page model owns navigation. SwiftUI can dismantle and
        // recreate this transient host while a start-page navigation is being
        // handed off, so tearing the host down must not cancel the load.
        host.detach(stopsLoading: false)
    }
}
