import SwiftUI

/// A place in the window's chrome whose content changes as the address bar
/// changes place, moved by Core Animation: the content for the last key
/// leaves toward where it travels as it fades, and the content for the new
/// key arrives from where it travels as it shows, each in a hosting view of
/// its own, so SwiftUI lays out and draws nothing while they move.
///
/// The stage is as wide as it is offered and as tall as the content for the
/// current key. Content on its way out keeps the frame it had, past the
/// stage's bottom where it was taller.
struct BrowserChromeMorphStage<Key: Equatable, Content: View>: NSViewRepresentable {
    /// Which content shows.
    let key: Key
    /// How far from where it rests the content for each key arrives from and
    /// leaves to.
    let travel: (Key) -> CGPoint
    /// The spring the content arrives and leaves along, or nil where it
    /// changes at once.
    let spring: Spring?
    @ViewBuilder let content: (Key) -> Content

    func makeNSView(context: Context) -> BrowserChromeMorphStageView<Key, Content> {
        BrowserChromeMorphStageView(key: key, content: content, environment: context.environment)
    }

    func updateNSView(_ view: BrowserChromeMorphStageView<Key, Content>, context: Context) {
        view.show(key, content: content, environment: context.environment, travel: travel, along: spring)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView: BrowserChromeMorphStageView<Key, Content>, context: Context
    ) -> CGSize? {
        nsView.sizeThatFits(proposal)
    }

    static func dismantleNSView(_ view: BrowserChromeMorphStageView<Key, Content>, coordinator: ()) {
        view.stop()
    }
}
