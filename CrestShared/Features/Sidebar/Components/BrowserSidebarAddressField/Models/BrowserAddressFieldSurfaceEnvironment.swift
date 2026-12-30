import SwiftUI

extension EnvironmentValues {
    /// Whether an address field draws its own surface under its contents.
    /// A field whose contents page with a Space swipe leaves it to one
    /// surface under them all, which stays as they slide.
    @Entry var browserAddressFieldDrawsSurface = true
}
