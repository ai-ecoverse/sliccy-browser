import SwiftUI
import UIKit

/// Tells a window's geometry how tall it is and which way its phone is held. A
/// phone turned from one side straight to the other keeps its size and its safe
/// area, so nothing in the layout says so, only the window's scene.
struct MobileWindowOrientationReader: UIViewRepresentable {
    // MARK: - Types

    /// Stands in the window to find its scene, and follows it from then on.
    final class SceneView: UIView {
        // MARK: - Static Variables

        /// How long the window has to turn between two looks at it.
        private static let restInterval: Duration = .milliseconds(150)
        /// How many looks a turn gets, which outlast a page's zoom.
        private static let looks = 20

        // MARK: - Variables

        private let geometry: MobileWindowGeometry
        private var observation: NSKeyValueObservation?
        private var straightening: Task<Void, Never>?

        /// Whether the window still stands the way its scene no longer does.
        private var standsAcrossScene: Bool {
            guard let window, let scene = window.windowScene else { return false }
            let size = scene.effectiveGeometry.coordinateSpace.bounds.size
            return size.width != size.height
                && window.bounds.size == CGSize(width: size.height, height: size.width)
        }

        /// Whether a page is on its way over the window or off it.
        private var isPresenting: Bool {
            guard let cover = window?.rootViewController?.presentedViewController else { return false }
            return cover.transitionCoordinator != nil
        }

        // MARK: - Initializers

        init(geometry: MobileWindowGeometry) {
            self.geometry = geometry
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        // MARK: - Actions - Following

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = window?.windowScene?.observe(\.effectiveGeometry, options: [.initial]) {
                [weak self, geometry] scene, _ in
                // UIKit changes a scene's geometry on the main thread, inside
                // the turn's own animation, which a hop would miss.
                MainActor.assumeIsolated {
                    geometry.setOrientation(scene.effectiveGeometry.interfaceOrientation)
                    geometry.setHeight(scene.effectiveGeometry.coordinateSpace.bounds.height)
                    self?.straightenOnceAtRest()
                }
            }
        }

        // MARK: - Actions - Straightening

        /// Turns the window with its scene if the system has not. While a page
        /// zooms over the window, the system holds the window from turning,
        /// and it never lets go when a folding iPhone changes displays
        /// meanwhile: the open display would show the closed one's layout on
        /// its side. A window put into its scene again takes the scene's way.
        private func straightenOnceAtRest() {
            straightening?.cancel()
            straightening = Task { [weak self] in
                var wasAtRest = false
                for _ in 0..<Self.looks {
                    try? await Task.sleep(for: Self.restInterval)
                    guard let self, !Task.isCancelled, standsAcrossScene else { return }
                    let isAtRest = !isPresenting
                    if isAtRest, wasAtRest {
                        putWindowIntoSceneAgain()
                        return
                    }
                    wasAtRest = isAtRest
                }
            }
        }

        private func putWindowIntoSceneAgain() {
            guard let window, let scene = window.windowScene else { return }
            let wasKey = window.isKeyWindow
            window.windowScene = nil
            window.windowScene = scene
            if wasKey { window.makeKey() }
        }
    }

    // MARK: - Variables

    let geometry: MobileWindowGeometry

    // MARK: - Actions - Following

    func makeUIView(context: Context) -> SceneView {
        SceneView(geometry: geometry)
    }

    func updateUIView(_ uiView: SceneView, context: Context) {}
}
