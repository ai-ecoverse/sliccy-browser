/// Whether pages are pictured for the cards an iPhone's or iPad's tab list
/// draws. Each window's pictures and the archive that keeps them from one
/// launch to the next go by this one answer.
@MainActor
enum MobileTabCardPictures {
    // MARK: - Static Variables

    /// The person's look for open tabs shows pictures, or half folding this
    /// device does whatever the look, so its cards have them from the start.
    static var areShown: Bool {
        let appearance = BrowserDeviceAppearanceStore.shared
        return appearance.openTabsLook.showsPictures
            || (appearance.cardsTakeFoldedHalf && MobileFoldingDevice.shared.folds)
    }
}
