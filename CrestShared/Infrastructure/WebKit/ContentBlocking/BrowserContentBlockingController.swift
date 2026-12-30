import Observation
import WebKit

/// One page owner's view of WebKit's built-in content blocking: the rules
/// WebKit's binding compiled for every page it builds, and which Spaces of the
/// owner's workspace changed their protection since the owner last applied it.
@MainActor
@Observable
final class BrowserContentBlockingController {
    // MARK: - Variables

    @ObservationIgnored private let rules: WebKitContentRules
    @ObservationIgnored private var reconciledState: BrowserContentBlockingSessionState?

    /// What the core said the last reconciliation put in force.
    @ObservationIgnored private var reconciledSites: [SiteContentBlocking]?
    @ObservationIgnored private var reconciledLists: ContentRuleListSet?

    /// Why the rules could not be compiled, when they could not.
    var errorDescription: String? { rules.errorDescription }
    /// The compiled rules a Space that blocks content applies, once compiled.
    var balancedRuleLists: [WKContentRuleList]? { rules.balancedRuleLists }
    var isAwaitingFirstLists: Bool { rules.isAwaitingFirstLists }

    // MARK: - Initializers

    /// A view of `rules`, or of no rules where no WebKit binding compiles any.
    init(rules: WebKitContentRules?) {
        self.rules = rules ?? WebKitContentRules(provider: nil)
    }

    // MARK: - Actions - Rules

    func prepare() async {
        await rules.prepare()
    }

    func invalidateRuleLists() {
        rules.invalidate()
    }

    /// Whether the core changed a site's blocking or its lists since the last
    /// reconciliation, so a page loaded now would keep the old ones.
    func isBehind(_ state: CoreState) -> Bool {
        reconciledSites.map { $0 != state.blockingSites || reconciledLists != state.contentRuleLists } ?? false
    }

    /// The next reconciliation puts what `state` says in force, compiling the
    /// core's lists again when they changed.
    func take(_ state: CoreState) {
        if reconciledSites != nil, reconciledLists != state.contentRuleLists { invalidateRuleLists() }
        reconciledSites = state.blockingSites
        reconciledLists = state.contentRuleLists
    }

    /// Prepares the rule lists the Spaces of `workspace` need under the
    /// device's `policy`, and answers what changed since the last
    /// reconciliation.
    func reconcile(in workspace: WorkspaceModel?, policy: ContentBlockingPolicy) async -> BrowserContentBlockingUpdate {
        let state = BrowserContentBlockingSessionState(workspace: workspace, policy: policy)
        if state.policiesBySpaceID.values.contains(where: \.blocksContent) {
            await prepare()
        }
        let update = BrowserContentBlockingUpdate(state: state, previousState: reconciledState)
        reconciledState = state
        return update
    }
}
