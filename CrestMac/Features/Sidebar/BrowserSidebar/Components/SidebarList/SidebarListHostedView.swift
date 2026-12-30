import SwiftUI

/// A view the native sidebar list hosts apart from its rows, such as the
/// selection's surface or the drop slot, in the environment SwiftUI gave the
/// list.
struct SidebarListHostedView<Content: View>: View {
    // MARK: - Variables

    let content: Content
    let environment: EnvironmentValues

    var body: some View {
        content.environment(\.self, environment)
    }
}
