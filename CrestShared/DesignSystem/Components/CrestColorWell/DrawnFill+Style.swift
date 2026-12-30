import SwiftUI

/// A fill as SwiftUI fills, strokes or tints with it: its one color, or its
/// gradient through the core's bends, which SwiftUI blends perceptually.
extension DrawnFill {
    // MARK: - Variables

    /// The fill as the person picked it.
    var picked: ColorFill { drawing.picked }

    var style: AnyShapeStyle { drawing.style }

    private var drawing: any DrawnFillStyling {
        switch self {
        case .solidDrawnFill(let fill): fill
        case .linearDrawnFill(let fill): fill
        case .radialDrawnFill(let fill): fill
        case .angularDrawnFill(let fill): fill
        }
    }
}

/// A case of `DrawnFill`, which knows how SwiftUI draws it.
private protocol DrawnFillStyling {
    var picked: ColorFill { get }
    var style: AnyShapeStyle { get }
}

extension SolidDrawnFill: DrawnFillStyling {
    fileprivate var style: AnyShapeStyle { AnyShapeStyle(middle.color) }
}

extension LinearDrawnFill: DrawnFillStyling {
    fileprivate var style: AnyShapeStyle {
        let radians = degrees * .pi / 180
        let end = UnitPoint(x: 0.5 + 0.5 * cos(radians), y: 0.5 + 0.5 * sin(radians))
        let start = UnitPoint(x: 1 - end.x, y: 1 - end.y)
        return AnyShapeStyle(LinearGradient.linearGradient(bends.gradient, startPoint: start, endPoint: end))
    }
}

extension RadialDrawnFill: DrawnFillStyling {
    fileprivate var style: AnyShapeStyle {
        AnyShapeStyle(EllipticalGradient.ellipticalGradient(bends.gradient, center: .center))
    }
}

extension AngularDrawnFill: DrawnFillStyling {
    fileprivate var style: AnyShapeStyle {
        AnyShapeStyle(AngularGradient.conicGradient(bends.gradient, center: .center, angle: .degrees(degrees)))
    }
}

extension [DrawnStop] {
    fileprivate var gradient: AnyGradient {
        Gradient(stops: map { Gradient.Stop(color: $0.color.color, location: $0.location) }).colorSpace(.perceptual)
    }
}
