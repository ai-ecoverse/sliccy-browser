#if CREST_CHROMIUM_HOST
    import AppKit

    extension NSView {
        // MARK: - Actions - Layout

        /// Lays a view the engine draws in over `area` of this one, in whole
        /// points measured from the area's top left. The layer the engine draws a
        /// page in follows its view by Core Animation's own resizing, which rounds
        /// each step up to a whole point. Through a resize in fractions of a point
        /// it grows past its view and never comes back, and a page drawn from that
        /// layer's top then stands above where its clicks land.
        func lay(_ view: NSView, over area: CGRect) {
            let size = CGSize(width: area.width.rounded(.up), height: area.height.rounded(.up))
            view.frame = CGRect(origin: CGPoint(x: area.minX, y: area.maxY - size.height), size: size)
            // A navigation can replace Chromium's renderer after its container was
            // laid out. Propagate the viewport even when its size is unchanged.
            view.setFrameSize(size)
        }
    }
#endif
