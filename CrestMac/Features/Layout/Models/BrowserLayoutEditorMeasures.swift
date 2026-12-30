import Foundation

/// Where the layout editor last had the core stand a layout, kept until what
/// that comes from changes, so its regions and its canvas share one answer: a
/// frame of a drag asks once, and one that changes nothing asks nothing.
@MainActor
final class BrowserLayoutEditorMeasures {
    // MARK: - Variables

    private var plan: BrowserLayoutPlan?
    private var last: (question: StandLayout, measure: BrowserLayoutEditorCanvas.Measure)?

    // MARK: - Actions - Measuring

    /// The plan the editor draws `layout` by.
    func plan(for layout: DeviceLayout) -> BrowserLayoutPlan {
        if let plan, plan.layout == layout { return plan }
        let plan = BrowserLayoutPlan(editing: layout)
        self.plan = plan
        return plan
    }

    /// Where `question`'s layout stands in the editor, as `facts` say it
    /// draws.
    func measure(_ question: StandLayout, by facts: BrowserLayoutEditorFacts) -> BrowserLayoutEditorCanvas.Measure {
        if let last, last.question == question { return last.measure }
        let standing = try? facts.core.query(question)
        let measure = BrowserLayoutEditorCanvas.Measure(
            question: question, plan: plan(for: question.layout),
            frame: BrowserLayoutEditorFrame(
                standing: standing, size: CGSize(width: question.facts.width, height: question.facts.height)),
            frames: BrowserLayoutEditorFrames(of: question.layout, standing: standing, facts: facts))
        last = (question, measure)
        return measure
    }
}
