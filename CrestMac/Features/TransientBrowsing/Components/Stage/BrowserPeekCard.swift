import SwiftUI

/// A Peek's card and its controls on the Peek's stage, laid out as SwiftUI
/// lays them out and carried along their motion by Core Animation.
struct BrowserPeekCard<Content: View>: NSViewRepresentable {
    let stage: BrowserPeekStage
    let content: Content
    let motion: BrowserTransientStageMotion

    func makeNSView(context: Context) -> BrowserPeekCardView<Content> {
        BrowserPeekCardView(content: content, environment: context.environment)
    }

    func updateNSView(_ view: BrowserPeekCardView<Content>, context: Context) {
        view.stage = stage
        stage.replayCard = { [weak view] in view?.play() }
        view.show(content, in: context.environment, moving: motion)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize, nsView: BrowserPeekCardView<Content>, context: Context
    ) -> CGSize? {
        nsView.sizeThatFits(proposal)
    }
}
