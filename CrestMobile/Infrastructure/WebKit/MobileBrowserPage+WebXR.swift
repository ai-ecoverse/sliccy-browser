import Metal
import UIKit
import WebKit

/// WebXR sessions, which WebKit offers a page on visionOS where its UI
/// delegate can open an immersive space for them. WebKit asks through methods
/// it doesn't declare publicly, as it does for picture in picture, and only
/// once the person acted on the page. The Digital Crown always leaves the
/// space.
extension MobileBrowserPage {
    // MARK: - Actions - Session

    /// Closes the immersive space of the page's WebXR session, if it has one.
    /// WebKit asks for that when the session ends, but not when the document
    /// or the web view it runs in goes away, which would leave the person in
    /// the space with every window hidden.
    func closeImmersiveSpace() {
        #if os(visionOS)
            MobileWebXRImmersiveSpace.shared.close(for: self)
        #endif
    }

    // MARK: - Actions - WebKit

    #if os(visionOS)
        @objc(_webView:supportedXRSessionFeatures:arFeatures:)
        func webView(
            _ webView: WKWebView, supportedXRSessionFeatures virtual: UnsafeMutablePointer<UInt>,
            arFeatures augmented: UnsafeMutablePointer<UInt>
        ) {
            virtual.pointee = MobileWebXRImmersiveSpace.Features.offered.rawValue
            augmented.pointee = 0
        }

        @objc(_webView:startXRSessionWithFeatures:colorFormat:depthFormat:completionHandler:)
        func webView(
            _ webView: WKWebView, startXRSessionWithFeatures features: UInt, colorFormat: MTLPixelFormat,
            depthFormat: MTLPixelFormat, completionHandler: @escaping @MainActor (AnyObject?, UIViewController?) -> Void
        ) {
            let usesWebGPU = MobileWebXRImmersiveSpace.Features(rawValue: features).contains(.webGPU)
            Task {
                let presentation = await MobileWebXRImmersiveSpace.shared.open(
                    for: self,
                    drawing: .init(colorFormat: colorFormat, depthFormat: depthFormat, usesWebGPU: usesWebGPU))
                completionHandler(presentation?.layerRenderer, presentation?.viewController)
            }
        }

        @objc(_webViewEndXRSession:withReason:)
        func webViewEndXRSession(_ webView: WKWebView, withReason reason: Int) {
            closeImmersiveSpace()
        }
    #endif
}
