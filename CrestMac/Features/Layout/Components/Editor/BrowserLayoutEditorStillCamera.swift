import IOSurface
import Metal
import QuartzCore

/// Draws a layer and all under it into an image as Core Animation shows it on
/// screen. AppKit's own way to draw a view into an image leaves out every
/// filter: a locked Space's blur, the grey of an unloaded tab's icon and a
/// folder's depth.
@MainActor
final class BrowserLayoutEditorStillCamera {
    // MARK: - Static Variables

    /// The one camera, or nil on a Mac without Metal.
    static let shared = BrowserLayoutEditorStillCamera()

    // MARK: - Variables

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    /// What draws, kept because each new one prepares its shaders again, and
    /// the colours it draws in.
    private var renderer: (draws: CARenderer, colors: CGColorSpace)?

    // MARK: - Initializers

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
    }

    // MARK: - Actions - Drawing

    /// Draws `layer` at `scale` in `colors` into an image a layer can show, and
    /// hands it to `show` once the graphics processor is done with it, which
    /// nothing waits for. Images arrive in the order they are asked for.
    func draw(
        _ layer: CALayer, scale: CGFloat, colors: CGColorSpace, show: @escaping @MainActor (IOSurfaceRef) -> Void
    ) {
        let size = layer.bounds.size
        let width = Int((size.width * scale).rounded())
        let height = Int((size.height * scale).rounded())
        guard width > 0, height > 0,
            let surface = IOSurfaceCreate(
                [
                    kIOSurfaceWidth: width, kIOSurfaceHeight: height, kIOSurfaceBytesPerElement: 4,
                    kIOSurfacePixelFormat: kCVPixelFormatType_32BGRA,
                ] as CFDictionary)
        else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        guard
            let texture = device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0),
            let end = queue.makeCommandBuffer()
        else { return }
        if let profile = colors.copyPropertyList() { IOSurfaceSetValue(surface, kIOSurfaceColorSpace, profile) }
        let renderer = renderer(into: texture, colors: colors)
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        borrow(layer) { layer in
            // Scaled to the image's pixels, and turned over, as the renderer
            // draws from the bottom up.
            let stand = CALayer()
            stand.bounds = CGRect(origin: .zero, size: size)
            stand.position = CGPoint(x: frame.midX, y: frame.midY)
            stand.transform = CATransform3DMakeScale(scale, -scale, 1)
            stand.addSublayer(layer)
            layer.frame = stand.bounds
            let root = CALayer()
            root.frame = frame
            root.addSublayer(stand)
            renderer.layer = root
            renderer.bounds = frame
            // The renderer draws only what is committed.
            CATransaction.flush()
            renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
            renderer.addUpdate(frame)
            renderer.render()
            renderer.endFrame()
            renderer.layer = nil
        }
        // The queue comes to this once it has done the renderer's work.
        nonisolated(unsafe) let image = surface
        end.addCompletedHandler { _ in
            DispatchQueue.main.async { show(image) }
        }
        end.commit()
    }

    /// The renderer, set to draw into `texture`: the one kept, unless the window
    /// went to a screen with other colours.
    private func renderer(into texture: any MTLTexture, colors: CGColorSpace) -> CARenderer {
        if let renderer, renderer.colors == colors {
            renderer.draws.setDestination(texture)
            return renderer.draws
        }
        let draws = CARenderer(
            mtlTexture: texture, options: [kCARendererMetalCommandQueue: queue, kCARendererColorSpace: colors])
        renderer = (draws, colors)
        return draws
    }

    /// Takes `layer` out of its window while `draw` runs, as the renderer draws
    /// none that is in one, and puts it back where it stood.
    private func borrow(_ layer: CALayer, _ draw: (CALayer) -> Void) {
        let parent = layer.superlayer
        let frame = layer.frame
        layer.removeFromSuperlayer()
        draw(layer)
        layer.removeFromSuperlayer()
        layer.frame = frame
        parent?.addSublayer(layer)
    }
}
