import SwiftUI

/// The house colors of Crest's identity, from the core's `DesignBrandPalette`,
/// shared by its public brand and its first-party app surfaces: cream, paper
/// and ink for grounds and text, Crest blue for anything a person can press or
/// select, and butter, coral and sky, the three paper banners of the mark, kept
/// for the mark, crests, gradients and marketing, never for actions. Space
/// colors remain user-owned and more expressive.
enum CrestBrandPalette {
    static let inkComponents = DesignBrandPalette.ink.color
    static let slateComponents = DesignBrandPalette.slate.color
    static let charcoalComponents = DesignBrandPalette.charcoal.color
    static let paperComponents = DesignBrandPalette.paper.color
    static let parchmentComponents = DesignBrandPalette.parchment.color
    static let butterComponents = DesignBrandPalette.butter.color
    static let coralComponents = DesignBrandPalette.coral.color
    static let skyComponents = DesignBrandPalette.sky.color

    static let ink = inkComponents.color
    static let paper = paperComponents.color
    static let crestBlue = DesignBrandPalette.crestBlue.color.color
    static let butter = butterComponents.color
    static let coral = coralComponents.color
    static let sky = skyComponents.color
    static let sage = DesignBrandPalette.sage.color.color
    static let markShadow = DesignBrandPalette.markShadow.color.color
}
