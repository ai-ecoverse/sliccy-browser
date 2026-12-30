import Observation
import WebKit

/// The content rules WebKit's binding compiles once for every page it builds:
/// Crest's balanced protection, which a Space that blocks content applies.
@MainActor
@Observable
final class WebKitContentRules {
    // MARK: - Variables

    /// Why the rules could not be compiled, when they could not.
    private(set) var errorDescription: String?
    /// The compiled rules in force, once compiled. They stay until the core's
    /// next lists have compiled, so no page goes without rules meanwhile.
    @ObservationIgnored private(set) var balancedRuleLists: [WKContentRuleList]?
    /// What compiles the rules; nil compiles none.
    @ObservationIgnored var provider: (any BrowserContentRuleListProviding)?
    /// The compile under way, which every window awaits.
    @ObservationIgnored private var compiling: Task<Void, Never>?
    /// Whether the core's lists are still to compile.
    @ObservationIgnored private var isOutdated = true

    /// Whether a page that loads now loads without the rules, and once more when
    /// they are ready.
    var isAwaitingFirstLists: Bool { balancedRuleLists == nil && errorDescription == nil }

    // MARK: - Initializers

    init(provider: (any BrowserContentRuleListProviding)?) {
        self.provider = provider
    }

    // MARK: - Actions - Compiling

    /// Puts the core's current lists in force, compiling them unless they
    /// already are, once for everyone who asks meanwhile.
    func prepare() async {
        if isOutdated, compiling == nil {
            compiling = Task { await compile() }
        }
        await compiling?.value
    }

    /// Compiles the core's lists, and again when they changed meanwhile.
    private func compile() async {
        while isOutdated {
            isOutdated = false
            do {
                balancedRuleLists = try await provider?.balancedRuleLists() ?? []
                errorDescription = nil
            } catch {
                errorDescription = error.localizedDescription
            }
        }
        // Lists that did not compile are tried again on the next preparation.
        isOutdated = errorDescription != nil
        compiling = nil
    }

    /// The core's lists changed, so the next preparation compiles them.
    func invalidate() {
        isOutdated = true
    }

    /// The rules a Space with `policy` applies: none until they are compiled.
    func ruleLists(for policy: ContentBlockingPolicy) -> [WKContentRuleList] {
        policy.blocksContent ? balancedRuleLists ?? [] : []
    }
}
