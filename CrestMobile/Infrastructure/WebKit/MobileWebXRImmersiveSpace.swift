#if os(visionOS)
    import CompositorServices
    import Metal
    import SwiftUI
    import Synchronization
    import UIKit

    /// The immersive space a page's WebXR session draws in, full around the
    /// person with every Crest window out of the way.
    ///
    /// WebKit draws the session itself, into the layer renderer this space
    /// hands it. It opens the space on its own only from a later release on,
    /// and until then asks the page's UI delegate for one, so this follows
    /// WebKit's own `WKWebXRImmersiveSpaceHost`. The device has one immersive
    /// space at a time, so every page shares this one.
    @MainActor
    final class MobileWebXRImmersiveSpace {
        // MARK: - Types

        /// What a WebXR session may ask of the device, as WebKit's
        /// `_WKXRSessionFeatureFlags` numbers it.
        struct Features: OptionSet {
            let rawValue: UInt

            static let viewer = Features(rawValue: 1 << 0)
            static let local = Features(rawValue: 1 << 1)
            static let localFloor = Features(rawValue: 1 << 2)
            static let webGPU = Features(rawValue: 1 << 6)

            /// What Crest offers every page. Hand tracking needs the person's
            /// permission; looking and pinching reach a page without it.
            static let offered: Features = [.viewer, .local, .localFloor, .webGPU]
        }

        /// How the page draws. A WebGL session leaves the formats open.
        struct Drawing {
            var colorFormat = MTLPixelFormat.invalid
            var depthFormat = MTLPixelFormat.invalid
            var usesWebGPU = false
        }

        /// An open space: what WebKit draws into, and the view controller whose
        /// view takes the person's looks and pinches.
        @MainActor
        struct Presentation {
            let layerRenderer: LayerRenderer
            let viewController: UIViewController
        }

        // MARK: - Static Variables

        static let shared = MobileWebXRImmersiveSpace()

        nonisolated fileprivate static let sceneID = "webxr-session"
        /// The windows that were open as the session started, which stay out of
        /// sight until the space closes. SwiftUI reads them off the main actor.
        nonisolated fileprivate static let hiddenScenes = Mutex<Set<String>>([])

        // MARK: - Variables

        fileprivate private(set) var drawing = Drawing()
        /// The page whose session has the space, from its request on.
        private weak var owner: AnyObject?
        private var scene: UIWindowScene?
        /// Whether the system still owes the last request an answer. That
        /// outlasts a page that leaves meanwhile, so the answer never goes to
        /// the next one's session.
        private var awaitsActivation = false
        private var opening: CheckedContinuation<Presentation?, Never>?

        // MARK: - Actions - Session

        /// Opens the space for `owner`, or answers nil when another session has
        /// it or the system opens none.
        func open(for owner: AnyObject, drawing: Drawing) async -> Presentation? {
            guard !awaitsActivation, scene == nil,
                let request = UISceneSessionActivationRequest(
                    hostingDelegateClass: MobileWebXRSceneDelegate.self, id: Self.sceneID)
            else { return nil }
            self.owner = owner
            self.drawing = drawing
            let windows = Set(UIApplication.shared.connectedScenes.map(\.session.persistentIdentifier))
            Self.hiddenScenes.withLock { $0 = windows }
            awaitsActivation = true
            return await withCheckedContinuation { continuation in
                opening = continuation
                UIApplication.shared.activateSceneSession(for: request) { _ in
                    Task { @MainActor in self.activationDidFail() }
                }
            }
        }

        /// Closes the space `owner`'s session has, which brings the windows
        /// back.
        func close(for owner: AnyObject) {
            guard self.owner === owner else { return }
            finishOpening(nil)
            closeScene()
        }

        private func closeScene() {
            guard let scene else { return }
            UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil)
        }

        private func finishOpening(_ presentation: Presentation?) {
            opening?.resume(returning: presentation)
            opening = nil
            if presentation == nil, scene == nil { owner = nil }
        }

        // MARK: - Actions - Scene

        fileprivate func sceneDidConnect(_ scene: UIWindowScene) {
            self.scene = scene
        }

        private func activationDidFail() {
            awaitsActivation = false
            finishOpening(nil)
        }

        /// The space closed: the session ended, or the person pressed the
        /// Digital Crown.
        fileprivate func sceneDidDisconnect() {
            scene = nil
            awaitsActivation = false
            finishOpening(nil)
        }

        /// The space is up. One whose page went away while it opened closes
        /// again.
        fileprivate func receive(_ layerRenderer: LayerRenderer) {
            awaitsActivation = false
            guard opening != nil, let viewController = scene?.keyWindow?.rootViewController else {
                finishOpening(nil)
                closeScene()
                return
            }
            finishOpening(Presentation(layerRenderer: layerRenderer, viewController: viewController))
        }
    }

    /// Declares the space and follows its scene, apart from the app's own
    /// scenes, so opening it needs no view of a browser window.
    @MainActor
    private final class MobileWebXRSceneDelegate: NSObject, UIHostingSceneDelegate {
        nonisolated static var rootScene: some Scene {
            ImmersiveSpace(id: MobileWebXRImmersiveSpace.sceneID) {
                CompositorLayer(configuration: MobileWebXRLayerConfiguration()) { layerRenderer in
                    MobileWebXRImmersiveSpace.shared.receive(layerRenderer)
                }
            }
            .immersionStyle(selection: .constant(.full), in: .full)
            ._orderOutScenes { MobileWebXRImmersiveSpace.hiddenScenes.withLock { $0 } }
        }

        func scene(
            _ scene: UIScene, willConnectTo session: UISceneSession,
            options connectionOptions: UIScene.ConnectionOptions
        ) {
            guard let scene = scene as? UIWindowScene else { return }
            MobileWebXRImmersiveSpace.shared.sceneDidConnect(scene)
        }

        func sceneDidDisconnect(_ scene: UIScene) {
            MobileWebXRImmersiveSpace.shared.sceneDidDisconnect()
        }
    }

    /// Sets the space's layer up the way WebKit draws into one.
    private struct MobileWebXRLayerConfiguration: CompositorLayerConfiguration {
        // MARK: - Types

        /// A switch CompositorServices exports without declaring it.
        private struct UndeclaredSwitch {
            private typealias Setter = @convention(c) (AnyObject, Bool) -> Void

            /// Lets WebKit's processes wait for each other's frames.
            static let sharedEvents = UndeclaredSwitch(name: "cp_layer_renderer_configuration_set_use_shared_events")
            /// Turns the image over, since WebGL draws from the bottom up.
            static let invertedContents = UndeclaredSwitch(
                name: "cp_layer_renderer_configuration_set_contents_inverted_vertically")

            let name: String

            func turnOn(in configuration: AnyObject) {
                guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return }
                unsafeBitCast(symbol, to: Setter.self)(configuration, true)
            }
        }

        // MARK: - Actions

        func makeConfiguration(
            capabilities: LayerRenderer.Capabilities, configuration: inout LayerRenderer.Configuration
        ) {
            let drawing = MobileWebXRImmersiveSpace.shared.drawing
            configuration.colorFormat = drawing.colorFormat == .invalid ? .bgra8Unorm_srgb : drawing.colorFormat
            #if targetEnvironment(simulator)
                configuration.colorUsage = [.renderTarget, .shaderRead, .pixelFormatView]
                configuration.depthUsage = [.renderTarget, .shaderRead, .pixelFormatView]
            #else
                configuration.layout = .layered
                if drawing.usesWebGPU {
                    configuration.depthFormat = drawing.depthFormat == .invalid ? .depth32Float : drawing.depthFormat
                    configuration.depthUsage = [.renderTarget, .shaderRead, .pixelFormatView]
                } else {
                    configuration.depthFormat = .depth32Float_stencil8
                }
            #endif
            let shared = configuration as __CP_OBJECT_cp_layer_renderer_configuration
            UndeclaredSwitch.sharedEvents.turnOn(in: shared)
            if !drawing.usesWebGPU { UndeclaredSwitch.invertedContents.turnOn(in: shared) }
            configuration = shared as LayerRenderer.Configuration
        }
    }
#endif
