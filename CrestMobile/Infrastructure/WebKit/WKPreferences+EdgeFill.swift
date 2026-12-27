import WebKit

extension WKPreferences {
    // MARK: - Types

    private typealias FeatureSetter = @convention(c) (AnyObject, Selector, Bool, AnyObject) -> Void

    // MARK: - Static Variables

    private static let featuresSelector = NSSelectorFromString("_features")
    private static let setEnabledSelector = NSSelectorFromString("_setEnabled:forFeature:")
    private static let edgeFillKey = "ContentInsetBackgroundFillEnabled"

    /// WebKit's switch for the solid strip it paints under a browser's bars, or
    /// nil for a WebKit that has none.
    static let edgeFill: NSObject? = {
        let preferences = WKPreferences.self as AnyObject
        guard preferences.responds(to: featuresSelector),
            let features = preferences.perform(featuresSelector)?.takeUnretainedValue() as? [NSObject]
        else { return nil }
        return features.first {
            $0.responds(to: NSSelectorFromString("key")) && $0.value(forKey: "key") as? String == edgeFillKey
        }
    }()

    // MARK: - Actions

    /// Keeps the page in sight under the floating bar. Where a fixed or sticky
    /// part of a page reaches the edge a bar covers, WebKit paints that edge a
    /// solid colour, which cuts the page off in a straight line above the bar.
    func showPagesUnderBars() {
        guard let edgeFill = Self.edgeFill, responds(to: Self.setEnabledSelector) else { return }
        let setter = unsafeBitCast(method(for: Self.setEnabledSelector), to: FeatureSetter.self)
        setter(self, Self.setEnabledSelector, false, edgeFill)
    }
}
