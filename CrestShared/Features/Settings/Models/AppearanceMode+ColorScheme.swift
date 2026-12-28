import SwiftUI

extension AppearanceMode {
    /// The scheme every window draws in, or nil to follow the system.
    var colorScheme: ColorScheme? {
        followsSystem ? nil : drawsDark ? .dark : .light
    }
}
