import Foundation

extension AppearanceNumber {
    /// `value` as the core keeps it: within the range, on the nearest step
    /// from the least, or the standard where it is not a number. A stale or
    /// hand-edited value so never draws past what the core allows.
    func bounded(_ value: Double) -> Double {
        guard value.isFinite else { return standard }
        let held = min(max(value, minimum), maximum)
        guard let step else { return held }
        // Nine decimal places, so a step such as 0.05 lands exactly.
        let snapped = minimum + ((held - minimum) / step).rounded() * step
        return min(max((snapped * 1e9).rounded() / 1e9, minimum), maximum)
    }
}
