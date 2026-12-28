import CoreGraphics
import Testing

@testable import Crest

@MainActor
@Suite("Picture in Picture Geometry")
struct BrowserPictureInPictureGeometryTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let aspect: CGFloat = 16.0 / 9.0

    @Test("Corner resize stops at display edge without pushing the anchored corner")
    func cornerResizeStopsAtDisplayEdge() {
        let initial = CGRect(x: 1068, y: 12, width: 360, height: 203)

        // Dragging bottom-left corner far past the bottom edge keeps top-right anchored.
        let bottomLeft = BrowserPictureInPictureWindow.resized(
            initial, to: 1200, in: screen, horizontal: -1, vertical: -1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(bottomLeft.maxX - initial.maxX) < 0.001)
        #expect(abs(bottomLeft.maxY - initial.maxY) < 0.001)
        #expect(bottomLeft.minY >= screen.minY)
        #expect(bottomLeft.minX >= screen.minX)
        #expect(bottomLeft.width == bottomLeft.width.rounded())
        #expect(bottomLeft.height == bottomLeft.height.rounded())

        // Dragging top-left corner far past the left edge keeps bottom-right anchored.
        let topLeft = BrowserPictureInPictureWindow.resized(
            initial, to: 2000, in: screen, horizontal: -1, vertical: 1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(topLeft.maxX - initial.maxX) < 0.001)
        #expect(abs(topLeft.minY - initial.minY) < 0.001)
        #expect(topLeft.minX >= screen.minX)
        #expect(topLeft.maxY <= screen.maxY)
        #expect(topLeft.width == topLeft.width.rounded())
        #expect(topLeft.height == topLeft.height.rounded())

        // Dragging top-right corner far past the right edge keeps bottom-left anchored.
        let topRight = BrowserPictureInPictureWindow.resized(
            initial, to: 1200, in: screen, horizontal: 1, vertical: 1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(topRight.minX - initial.minX) < 0.001)
        #expect(abs(topRight.minY - initial.minY) < 0.001)
        #expect(topRight.maxX <= screen.maxX)
        #expect(topRight.maxY <= screen.maxY)
        #expect(topRight.width == topRight.width.rounded())
        #expect(topRight.height == topRight.height.rounded())

        // Dragging bottom-right corner keeps top-left anchored.
        let bottomRight = BrowserPictureInPictureWindow.resized(
            initial, to: 1200, in: screen, horizontal: 1, vertical: -1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(bottomRight.minX - initial.minX) < 0.001)
        #expect(abs(bottomRight.maxY - initial.maxY) < 0.001)
        #expect(bottomRight.maxX <= screen.maxX)
        #expect(bottomRight.minY >= screen.minY)
        #expect(bottomRight.width == bottomRight.width.rounded())
        #expect(bottomRight.height == bottomRight.height.rounded())
    }

    @Test("Side resize stops at display edge without shifting the opposite edge")
    func sideResizeStopsAtDisplayEdge() {
        let initial = CGRect(x: 1068, y: 12, width: 360, height: 203)

        // Expanding right edge into the right screen boundary keeps the left edge fixed.
        let rightDrag = BrowserPictureInPictureWindow.resized(
            initial, to: 900, in: screen, horizontal: 1, vertical: 0,
            borderWidth: 0, aspect: aspect)
        #expect(abs(rightDrag.minX - initial.minX) < 0.001)
        #expect(rightDrag.maxX <= screen.maxX)
        #expect(rightDrag.width == rightDrag.width.rounded())
        #expect(rightDrag.height == rightDrag.height.rounded())

        // Expanding bottom edge into the bottom screen boundary keeps the top edge fixed.
        let bottomDrag = BrowserPictureInPictureWindow.resized(
            initial, to: 900, in: screen, horizontal: 0, vertical: -1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(bottomDrag.maxY - initial.maxY) < 0.001)
        #expect(bottomDrag.minY >= screen.minY)
        #expect(bottomDrag.width == bottomDrag.width.rounded())
        #expect(bottomDrag.height == bottomDrag.height.rounded())

        // Expanding left edge with a border keeps the right edge fixed and aspect ratio intact.
        let border: CGFloat = 6
        let bordered = CGRect(x: 1056, y: 12, width: 372, height: 215)
        let leftDrag = BrowserPictureInPictureWindow.resized(
            bordered, to: 800, in: screen, horizontal: -1, vertical: 0,
            borderWidth: border, aspect: aspect)
        #expect(abs(leftDrag.maxX - bordered.maxX) < 0.001)
        #expect(leftDrag.width == leftDrag.width.rounded())
        #expect(leftDrag.height == leftDrag.height.rounded())
        let contentAspect = (leftDrag.width - border * 2) / (leftDrag.height - border * 2)
        #expect(abs(contentAspect - aspect) < 0.01)
    }

    @Test("Corner drag width delta is continuous across opposing axis signs")
    func cornerDragDeltaIsContinuous() {
        // Crossing |dx| == |dy * aspect| with opposing outward signs must never jump.
        let dx: CGFloat = -60
        let crossingY = -60 / aspect
        let before = BrowserPictureInPictureWindow.resizeWidthDelta(
            dx: dx, dy: crossingY + 0.5, horizontalEdge: -1, verticalEdge: 1, aspect: aspect)
        let after = BrowserPictureInPictureWindow.resizeWidthDelta(
            dx: dx, dy: crossingY - 0.5, horizontalEdge: -1, verticalEdge: 1, aspect: aspect)
        #expect(abs(before - after) < 1.0)

        // Dragging along the exact outward aspect diagonal tracks the pointer 1:1.
        let diagonal = BrowserPictureInPictureWindow.resizeWidthDelta(
            dx: -100, dy: 100 / aspect, horizontalEdge: -1, verticalEdge: 1, aspect: aspect)
        #expect(abs(diagonal - 100) < 0.001)
    }

    @Test("Minimum width is respected without drifting the anchored corner")
    func minimumWidthRespectsAnchor() {
        let initial = CGRect(x: 1068, y: 12, width: 360, height: 203)
        let shrunk = BrowserPictureInPictureWindow.resized(
            initial, to: 40, in: screen, horizontal: -1, vertical: 1,
            borderWidth: 0, aspect: aspect)
        #expect(abs(shrunk.width - BrowserPictureInPictureWindow.minimumWidth) < 0.001)
        #expect(abs(shrunk.maxX - initial.maxX) < 0.001)
        #expect(abs(shrunk.minY - initial.minY) < 0.001)
        #expect(shrunk.width == shrunk.width.rounded())
        #expect(shrunk.height == shrunk.height.rounded())
    }

    @Test("Resize and aspect updates always produce whole-point dimensions")
    func resizeAndAspectUpdatesUseWholePoints() {
        let initial = CGRect(x: 700, y: 200, width: 360, height: 203)
        let candidateWidths: [CGFloat] = [213.25, 247.5, 319.75, 360, 411.5, 523.25, 640.75]

        for targetWidth in candidateWidths {
            let resized = BrowserPictureInPictureWindow.resized(
                initial, to: targetWidth, in: screen, horizontal: -1, vertical: 1,
                borderWidth: 0, aspect: aspect)
            #expect(resized.width == resized.width.rounded())
            #expect(resized.height == resized.height.rounded())
            #expect(abs(resized.maxX - initial.maxX) < 0.001)
            #expect(abs(resized.minY - initial.minY) < 0.001)
        }

        // Aspect-ratio updates (e.g. 4:3, 21:9, portrait 9:16) also stay on whole points.
        for updatedAspect: CGFloat in [4.0 / 3.0, 21.0 / 9.0, 9.0 / 16.0] {
            let updated = BrowserPictureInPictureWindow.resized(
                initial, to: initial.width, in: screen, horizontal: -1, vertical: 1,
                borderWidth: 6, aspect: updatedAspect)
            #expect(updated.width == updated.width.rounded())
            #expect(updated.height == updated.height.rounded())
            #expect(abs(updated.maxX - initial.maxX) < 0.001)
            #expect(abs(updated.minY - initial.minY) < 0.001)
        }

        // Fractional border widths round consistently to whole points and preserve aspect ratio.
        let fractionalBorder: CGFloat = 5.5
        let roundedBorder = fractionalBorder.rounded()
        let bordered = BrowserPictureInPictureWindow.resized(
            initial, to: 500, in: screen, horizontal: -1, vertical: 1,
            borderWidth: fractionalBorder, aspect: aspect)
        #expect(bordered.width == bordered.width.rounded())
        #expect(bordered.height == bordered.height.rounded())
        let contentAspect = (bordered.width - roundedBorder * 2) / (bordered.height - roundedBorder * 2)
        #expect(abs(contentAspect - aspect) < 0.01)
    }

    @Test("Frame animation interpolation produces whole-point dimensions at every step")
    func frameAnimationInterpolationUsesWholePoints() {
        let from = CGRect(x: 120.25, y: 310.5, width: 640.5, height: 360.25)
        let to = CGRect(x: 1068, y: 12, width: 360, height: 203)

        for step in 0...20 {
            let progress = CGFloat(step) / 20.0
            let frame = BrowserPictureInPictureWindow.interpolatedFrame(from: from, to: to, progress: progress)
            #expect(frame.width == frame.width.rounded())
            #expect(frame.height == frame.height.rounded())
            #expect(frame.width >= 1)
            #expect(frame.height >= 1)
        }

        let finalFrame = BrowserPictureInPictureWindow.interpolatedFrame(from: from, to: to, progress: 1)
        #expect(finalFrame == to)
    }
}
