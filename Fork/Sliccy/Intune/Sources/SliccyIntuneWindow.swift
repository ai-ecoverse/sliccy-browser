#if SLICCY_INTUNE
    import SwiftUI
    import UIKit

    extension View {
        /// Runs the window this view is in under the managed account while
        /// `store` shows the Work Space, and unmanaged otherwise, as Intune
        /// needs before the window shows a Space's content. Says in `notices`
        /// when the device keeps a Work Space that can't be opened now.
        func sliccyIntuneWindow(
            showing store: BrowserStore, isPrivate: Bool, notices: BrowserNotices
        ) -> some View {
            modifier(SliccyIntuneWindowIdentity(store: store, isPrivate: isPrivate, notices: notices))
        }
    }

    /// Tells Intune whose data the window shows each time its Space changes.
    private struct SliccyIntuneWindowIdentity: ViewModifier {
        let store: BrowserStore
        let isPrivate: Bool
        let notices: BrowserNotices

        @State private var window: UIWindow?

        func body(content: Content) -> some View {
            content
                .background(SliccyWindowReader(window: $window))
                .onChange(
                    of: Shown(
                        window: window.map(ObjectIdentifier.init), space: store.shownSpace?.id, isPrivate: isPrivate),
                    initial: true
                ) {
                    guard let window else { return }
                    SliccyIntune.shared.windowShows(store, isPrivate: isPrivate, in: window)
                }
                .onChange(of: SliccyIntune.shared.unreadable, initial: true) { _, unreadable in
                    guard let unreadable else { return }
                    notices.show(BrowserNotice(message: unreadable, systemImage: "briefcase.fill"))
                }
        }

        /// What decides the window's account.
        private struct Shown: Equatable {
            let window: ObjectIdentifier?
            let space: UUID?
            let isPrivate: Bool
        }
    }

    /// Reads the UIKit window a SwiftUI view is in.
    struct SliccyWindowReader: UIViewRepresentable {
        @Binding var window: UIWindow?

        func makeUIView(context: Context) -> ReaderView {
            let view = ReaderView()
            view.found = { window = $0 }
            return view
        }

        func updateUIView(_ view: ReaderView, context: Context) {}

        final class ReaderView: UIView {
            var found: ((UIWindow?) -> Void)?

            override func didMoveToWindow() {
                super.didMoveToWindow()
                let window = window
                DispatchQueue.main.async { [found] in found?(window) }
            }
        }
    }
#endif
