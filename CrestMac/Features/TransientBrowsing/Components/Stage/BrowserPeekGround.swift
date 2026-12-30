import SwiftUI

/// The dimmed ground under a Peek's card, on the Peek's stage.
struct BrowserPeekGround: NSViewRepresentable {
    let stage: BrowserPeekStage
    let scrim: BrowserTransientStageScrim

    func makeNSView(context: Context) -> BrowserPeekGroundView {
        let view = BrowserPeekGroundView()
        view.stage = stage
        stage.ground = view
        return view
    }

    func updateNSView(_ view: BrowserPeekGroundView, context: Context) {
        view.stage = stage
        if stage.ground !== view { stage.ground = view }
        view.show(scrim)
    }
}
