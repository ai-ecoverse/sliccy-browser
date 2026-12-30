import Foundation
import Observation

/// What one open window shows, as the read model keeps it: each field of the
/// core's `WindowState` observed on its own, and the tabs it shows observed
/// as Space and tab pairs, so a sidebar row reads only whether its own tab is
/// shown in its own Space and showing another tab redraws two rows and no
/// list. Written by hand for those slots; `CoreReadModelTests` fails when
/// `WindowState` gains a field this model does not carry. Each value is stored
/// before it is announced; see `BrowserStoreFirstObservable`.
@MainActor
@Observable
final class WindowStateModel: ObservedModel, Identifiable {
    // MARK: - Types

    /// One tab in the Space whose slot of the window holds it. A pinned tab a
    /// Sub-Space group shares can be remembered in several Spaces, so the tab
    /// alone does not say which Space shows it.
    private struct ShownTabKey: Hashable {
        let spaceID: UUID
        let tabID: UUID
    }

    /// Each retained Space observes its own presentation, so changing a tab
    /// never invalidates the content trees of neighboring Spaces.
    @MainActor
    @Observable
    fileprivate final class SpacePresentation: BrowserStoreFirstObservable {
        var tabID: UUID? {
            get { observed(\.tabIDStorage, as: \.tabID) }
            set { publish(newValue, into: \.tabIDStorage, as: \.tabID) }
        }
        @ObservationIgnored private var tabIDStorage: UUID?
        var cards: ShownCards? {
            get { observed(\.cardsStorage, as: \.cards) }
            set {
                let couldClearOthers = cardsStorage?.canClearOthers ?? true
                publish(newValue, into: \.cardsStorage, as: \.cards)
                if couldClearOthers != (cardsStorage?.canClearOthers ?? true) {
                    withMutation(keyPath: \.canClearOthers) {}
                }
            }
        }
        @ObservationIgnored private var cardsStorage: ShownCards?

        var canClearOthers: Bool {
            access(keyPath: \.canClearOthers)
            return cardsStorage?.canClearOthers ?? true
        }

        init(tabID: UUID?, cards: ShownCards?) {
            tabIDStorage = tabID
            cardsStorage = cards
        }
    }

    // MARK: - Variables

    let id: UUID
    private(set) var workspaceID: UUID {
        get { observed(\.workspaceIDStorage, as: \.workspaceID) }
        set { publish(newValue, into: \.workspaceIDStorage, as: \.workspaceID) }
    }
    @ObservationIgnored private var workspaceIDStorage: UUID
    private(set) var shownSpaceID: UUID {
        get { observed(\.shownSpaceIDStorage, as: \.shownSpaceID) }
        set { publish(newValue, into: \.shownSpaceIDStorage, as: \.shownSpaceID) }
    }
    @ObservationIgnored private var shownSpaceIDStorage: UUID
    /// The tab the window shows in each Space it has shown. Reading it
    /// observes every Space's; a row reads `showsTab(_:in:)` instead.
    private(set) var shownTabs: [ShownTab] {
        get { observed(\.shownTabsStorage, as: \.shownTabs) }
        set { publish(newValue, into: \.shownTabsStorage, as: \.shownTabs) }
    }
    @ObservationIgnored private var shownTabsStorage: [ShownTab]
    private(set) var splitColumnShares: [SplitColumnShares] {
        get { observed(\.splitColumnSharesStorage, as: \.splitColumnShares) }
        set { publish(newValue, into: \.splitColumnSharesStorage, as: \.splitColumnShares) }
    }
    @ObservationIgnored private var splitColumnSharesStorage: [SplitColumnShares]
    /// The tabs the window's content shows side by side in each Space where
    /// it shows a tab. A view reads one Space's through `cards(in:)`.
    private(set) var cards: [ShownCards] {
        get { observed(\.cardsStorage, as: \.cards) }
        set { publish(newValue, into: \.cardsStorage, as: \.cards) }
    }
    @ObservationIgnored private var cardsStorage: [ShownCards]
    @ObservationIgnored private var spacePresentations: [UUID: SpacePresentation] = [:]
    /// The tabs the window shows in any Space, one per Space it has shown,
    /// each observed on its own. A sidebar row reads `showsTab(_:in:)`
    /// instead because a shared pin can be remembered in several Spaces.
    let shownTabIDs: ObservedSet<UUID>
    /// The Space in which the window shows each tab, observed pair by pair.
    /// Shared pinned tabs can appear in several Spaces' sidebars, so a row
    /// reads its own pair rather than the tab alone.
    private let shownTabKeys: ObservedSet<ShownTabKey>
    /// The commands the window cannot run now, each observed on its own, so a
    /// menu item redraws only when its own command changes.
    let unavailableCommands: ObservedSet<BrowserCommand>
    /// Whether the window lays every Space out over its pages, as the Space
    /// manager does.
    private(set) var showsSpaceManager: Bool {
        get { observed(\.showsSpaceManagerStorage, as: \.showsSpaceManager) }
        set { publish(newValue, into: \.showsSpaceManagerStorage, as: \.showsSpaceManager) }
    }
    @ObservationIgnored private var showsSpaceManagerStorage: Bool
    /// Whether the window went to the Space it shows for the tab it shows
    /// there, which then opens, rather than for the Space itself.
    private(set) var cameForTab: Bool {
        get { observed(\.cameForTabStorage, as: \.cameForTab) }
        set { publish(newValue, into: \.cameForTabStorage, as: \.cameForTab) }
    }
    @ObservationIgnored private var cameForTabStorage: Bool
    /// How many more tabs may be pinned in the Space the window shows, as its
    /// layout has room for them: none or less while its pinned tabs are full.
    private(set) var pinnedRoom: Int {
        get { observed(\.pinnedRoomStorage, as: \.pinnedRoom) }
        set { publish(newValue, into: \.pinnedRoomStorage, as: \.pinnedRoom) }
    }
    @ObservationIgnored private var pinnedRoomStorage: Int

    var value: WindowState {
        WindowState(
            id: id, workspaceID: workspaceID, shownSpaceID: shownSpaceID, shownTabs: shownTabs,
            splitColumnShares: splitColumnShares, cards: cards,
            unavailableCommands: BrowserCommand.all.filter(unavailableCommands.members.contains),
            showsSpaceManager: showsSpaceManager, cameForTab: cameForTab, pinnedRoom: pinnedRoom)
    }

    // MARK: - Initializers

    init(_ value: WindowState) {
        id = value.id
        workspaceIDStorage = value.workspaceID
        shownSpaceIDStorage = value.shownSpaceID
        shownTabsStorage = value.shownTabs
        splitColumnSharesStorage = value.splitColumnShares
        cardsStorage = value.cards
        shownTabIDs = ObservedSet(Set(value.shownTabs.compactMap(\.tabID)))
        shownTabKeys = ObservedSet(Set(value.shownTabs.compactMap(Self.shownTabKey)))
        unavailableCommands = ObservedSet(Set(value.unavailableCommands))
        showsSpaceManagerStorage = value.showsSpaceManager
        cameForTabStorage = value.cameForTab
        pinnedRoomStorage = value.pinnedRoom
    }

    // MARK: - Actions - Reading

    /// The tabs the window's content shows side by side in the Space, or nil
    /// where it shows no tab.
    func cards(in spaceID: UUID) -> ShownCards? {
        _ = presentation(in: spaceID).cards
        return cardsStorage.first { $0.spaceID == spaceID }
    }

    /// Whether Clear Other Tabs is available given the Space has current tabs.
    /// The seam observes this independently of which cards the window shows.
    func canClearOthers(in spaceID: UUID) -> Bool {
        _ = presentation(in: spaceID).canClearOthers
        return cardsStorage.first { $0.spaceID == spaceID }?.canClearOthers ?? true
    }

    /// Whether the window shows `tabID` in `spaceID`, observed by that tab
    /// and Space pair, so showing another tab redraws only the rows it joins
    /// or leaves.
    func showsTab(_ tabID: UUID, in spaceID: UUID) -> Bool {
        shownTabKeys.contains(ShownTabKey(spaceID: spaceID, tabID: tabID))
    }

    /// The tab shown in one Space, observed independently of every other
    /// Space, split arrangement, and command availability.
    func shownTabID(in spaceID: UUID) -> UUID? {
        _ = presentation(in: spaceID).tabID
        return shownTabsStorage.first { $0.spaceID == spaceID }?.tabID
    }

    private static func shownTabKey(of shown: ShownTab) -> ShownTabKey? {
        shown.tabID.map { ShownTabKey(spaceID: shown.spaceID, tabID: $0) }
    }

    private func presentation(in spaceID: UUID) -> SpacePresentation {
        if let held = spacePresentations[spaceID] { return held }
        let presentation = SpacePresentation(
            tabID: shownTabsStorage.first { $0.spaceID == spaceID }?.tabID,
            cards: cardsStorage.first { $0.spaceID == spaceID })
        spacePresentations[spaceID] = presentation
        return presentation
    }

    // MARK: - Actions - Changes

    /// Takes the window's next value, announcing only the fields that differ
    /// and the tabs that are shown or no longer shown.
    func update(_ value: WindowState) {
        precondition(value.id == id, "A WindowStateModel takes only its own WindowState's values.")
        workspaceID = value.workspaceID
        // Said before the Space, so whoever hears the window arrive knows why.
        cameForTab = value.cameForTab
        shownSpaceID = value.shownSpaceID
        shownTabs = value.shownTabs
        splitColumnShares = value.splitColumnShares
        cards = value.cards
        shownTabIDs.replace(with: Set(value.shownTabs.compactMap(\.tabID)))
        shownTabKeys.replace(with: Set(value.shownTabs.compactMap(Self.shownTabKey)))
        unavailableCommands.replace(with: Set(value.unavailableCommands))
        showsSpaceManager = value.showsSpaceManager
        pinnedRoom = value.pinnedRoom
        // Store the whole record before announcing any scoped presentation.
        // A reader notified of one Space can already read the others' values.
        for (spaceID, presentation) in spacePresentations {
            presentation.tabID = shownTabsStorage.first { $0.spaceID == spaceID }?.tabID
            presentation.cards = cardsStorage.first { $0.spaceID == spaceID }
        }
    }
}

extension WindowStateModel: BrowserStoreFirstObservable {}
