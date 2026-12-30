import SwiftUI

// MARK: - Types

/// What a tab wears for one status now: its symbol and tint, what it says,
/// what pressing it offers, and how it dresses the whole tab. A mark with one
/// action is a button that runs it; one with several opens a menu of them.
/// Sound is blue, as a playing tab is elsewhere on the Mac; sharing is purple,
/// as the system marks a screen being shared; an agent wears its own brand's
/// colour.
@MainActor
struct BrowserTabStatusMark: Equatable {
    // MARK: - Static Variables

    /// Another page shows this tab.
    static let shared = Self(.shared, tint: .purple, surface: .outline)

    /// The tab's page shows another tab.
    static let sharing = Self(.sharing, tint: .purple)

    /// The page still plays, with its sound muted.
    static let muted = Self(.muted, tint: .blue)

    /// The page plays sound someone can hear.
    static let playing = Self(.playing, tint: .blue, surface: .equalizer)

    /// The tab has an open Peek.
    static let peek = Self(
        symbol: "eye.fill",
        tint: .indigo,
        title: LocalizedStringResource("Peek Open", comment: "A tab's mark while it has an open Peek."),
        actions: [.showPeek]
    )

    // MARK: - Variables

    let symbol: String

    /// The color the mark's badge is filled with, so each kind of status reads
    /// at a glance.
    let tint: Color

    /// The color the mark's symbol takes on its badge, which reads over the
    /// tint.
    let glyph: Color

    /// What the mark says the tab is doing: its tooltip, and what VoiceOver
    /// reads for it.
    let title: LocalizedStringResource

    /// What the mark offers, in the order its menu lists them.
    let actions: [BrowserTabStatusAction]

    /// How the mark dresses the whole tab, when it does.
    let surface: BrowserTabStatusSurface?

    // MARK: - Initializers

    /// The mark of a status the core names, in its words, with its symbol and
    /// its actions.
    private init(_ kind: TabStatusKind, tint: Color, surface: BrowserTabStatusSurface? = nil) {
        self.init(
            symbol: kind.symbol, tint: tint, title: kind.title,
            actions: kind.actions.map(BrowserTabStatusAction.init), surface: surface)
    }

    private init(
        symbol: String, tint: Color, glyph: Color = .white, title: LocalizedStringResource,
        actions: [BrowserTabStatusAction], surface: BrowserTabStatusSurface? = nil
    ) {
        self.symbol = symbol
        self.tint = tint
        self.glyph = glyph
        self.title = title
        self.actions = actions
        self.surface = surface
    }

    // MARK: - Actions - Agents

    #if os(macOS)
        /// The tab an agent uses, in the agent's colour, named for it.
        static func agent(_ session: AgentSessionState) -> Self {
            let tint = (session.color ?? .agentDefault).color
            return Self(
                symbol: "sparkles",
                tint: tint,
                glyph: tint.readableForeground(colorScheme: .light),
                title: LocalizedStringResource(
                    "Used by \(session.name)", comment: "A tab's mark while an agent uses it."),
                actions: [.stopAgent, .disconnectAgent],
                surface: .outline
            )
        }
    #endif

    // MARK: - Equatable

    /// A mark is its symbol, colour and words; its actions follow from them.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.symbol == rhs.symbol && lhs.tint == rhs.tint && lhs.title == rhs.title
    }
}

/// The mark of each status the core names.
private struct BrowserTabStatusMarks: TabStatusKindVisitor {
    func shared() -> BrowserTabStatusMark { .shared }
    func sharing() -> BrowserTabStatusMark { .sharing }
    func muted() -> BrowserTabStatusMark { .muted }
    func playing() -> BrowserTabStatusMark { .playing }
}

/// Something a tab's page is doing that the tab wears a mark for while it
/// lasts. Each status reads the page and answers with the mark it shows now,
/// or none. `all` is the order a row draws the marks in and the order a pinned
/// tile picks its one badge from, so adding a status is adding an instance.
@MainActor
struct BrowserTabStatus {
    // MARK: - Static Variables

    #if os(macOS)
        /// An agent the person allowed uses the tab.
        static let agent = Self { tab in tab.agentSession.map(BrowserTabStatusMark.agent) }
    #endif

    /// Another page shows this tab.
    static let shared = Self { tab in tab.isShared ? .shared : nil }

    /// The tab's page shows another tab.
    static let sharing = Self { tab in tab.isSharing ? .sharing : nil }

    /// The page plays sound, heard or muted, as the core says.
    static let audio = Self { tab in tab.mediaSession?.status?.visit(with: BrowserTabStatusMarks()) }

    /// The tab has an open Peek in this window.
    static let peek = Self { tab in tab.hasOpenPeek ? .peek : nil }

    #if os(macOS)
        static let all = [agent, shared, sharing, audio, peek]
    #else
        static let all = [shared, sharing, audio, peek]
    #endif

    // MARK: - Variables

    /// The mark the tab wears for the status now, or nil while its page is not
    /// doing it. Reading it observes what it reads of the page.
    let mark: @MainActor (BrowserTabStatusSource) -> BrowserTabStatusMark?

    // MARK: - Initializers

    private init(mark: @escaping @MainActor (BrowserTabStatusSource) -> BrowserTabStatusMark?) {
        self.mark = mark
    }

    // MARK: - Actions - Reading

    /// The marks the tab wears now, in the order of `all`.
    static func marks(of tab: BrowserTabStatusSource) -> [BrowserTabStatusMark] {
        all.compactMap { $0.mark(tab) }
    }

    /// Marks for an unloaded tab without a resident page: skips audio and
    /// tab-sharing checks that require a live page while still checking
    /// active agent sessions and open Peeks when any exist.
    static func unloadedMarks(of tab: BrowserTabStatusSource) -> [BrowserTabStatusMark] {
        var marks: [BrowserTabStatusMark] = []
        #if os(macOS)
            if let mark = agent.mark(tab) { marks.append(mark) }
        #endif
        if let mark = peek.mark(tab) { marks.append(mark) }
        return marks
    }
}
