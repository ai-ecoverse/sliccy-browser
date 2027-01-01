#if SLICCY_INTUNE
    import SwiftUI
    import UIKit

    /// The work account in Settings: signing in, which gives the device a
    /// Work Space once the organization manages the account, and removing it,
    /// which wipes the Work Space.
    struct SliccyWorkAccountSection: View {
        private var intune: SliccyIntune { .shared }

        @State private var window: UIWindow?

        var body: some View {
            Section {
                if intune.managedAccountID != nil {
                    Label(intune.accountName ?? String(localized: "Work Account"), systemImage: "briefcase.fill")
                    Button(role: .destructive) {
                        intune.signOut()
                    } label: {
                        Label("Remove Work Account", systemImage: "person.crop.circle.badge.minus")
                    }
                } else {
                    Button {
                        intune.signIn(over: window)
                    } label: {
                        Label("Sign In with Work Account", systemImage: "briefcase")
                    }
                    .disabled(intune.isSigningIn)
                }
            } footer: {
                if let problem = intune.problem ?? intune.unreadable {
                    Text(problem)
                }
            }
            .background(SliccyWindowReader(window: $window))
        }
    }
#endif
