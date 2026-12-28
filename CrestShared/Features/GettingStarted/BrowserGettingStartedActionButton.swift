import SwiftUI

/// A practice action's button, in the words and symbol the guide showing it
/// uses. The core makes the edit on the practice workspace.
struct BrowserGettingStartedActionButton: View {
    let practice: BrowserGettingStartedPractice
    let action: PracticeAction
    let title: LocalizedStringResource
    let symbol: String

    var body: some View {
        Button(title, systemImage: symbol) { practice.perform(action) }
            .buttonStyle(action.isPrimary ? .crestPrimary : .crestSecondary)
    }
}
