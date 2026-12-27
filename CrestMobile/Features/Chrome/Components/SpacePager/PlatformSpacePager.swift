import SwiftUI

/// Touch follows the native scroll view continuously. The shared sidebar still
/// owns selection and page activation; neither is changed for every drag frame.
/// Only a scroll a person drives settles on another Space: a hardware keyboard's
/// focus also scrolls this view, and the pager then returns to the selected one.
/// A Space chosen further away than next door scrolls in as a neighbour does:
/// the strip puts it next door until the scroll comes to rest. A Space chosen
/// in the switcher slides in first and is selected once the scroll comes to
/// rest, as a swiped one is. Selecting it first had the window lay the Space
/// out before the slide could move, which held it back until it was all but
/// over.
struct PlatformSpacePager<Content: View>: View {
    // MARK: - Types

    /// What a slide to a chosen Space depends on. When it changes, the pager
    /// hands its choices a new way to start one.
    private struct ChoiceInputs: Equatable {
        let presentation: ObjectIdentifier?
        let spaceIDs: [UUID]
        let isInteractionLocked: Bool
        let reduceMotion: Bool
    }

    /// What putting the pager right depends on: a Space chosen meanwhile takes
    /// over from the one before.
    private struct Stray: Equatable {
        let isAstray: Bool
        let selectedSpaceID: UUID
    }

    // MARK: - Static Variables

    /// How long the pager waits to see whether it stays where it was put, and
    /// how often it is put there. A window whose layout is on its way to
    /// another size takes it along with every frame.
    private static var settleInterval: Duration { .milliseconds(60) }
    private static var settleLimit: Int { 30 }

    // MARK: - Variables

    let spaces: [SpaceModel]
    let selectedSpaceID: UUID
    let isInteractionLocked: Bool
    let selectSpace: (UUID) -> UUID
    @ViewBuilder let content: (SpaceModel, Bool) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spacePagerPresentation) private var presentation
    @State private var progress = TouchSpacePagerProgress()
    @State private var choices = TouchSpacePagerChoices()
    @State private var visibleSpaceID: UUID?
    /// The order the strip runs along while it scrolls to a Space further
    /// away than next door, or nil for the Spaces' own order.
    @State private var jumpOrder: [UUID]?
    /// Whether a jump has just come to rest, and the strip taking the Spaces'
    /// own order again has to bring the Space it reached back on screen.
    @State private var isEndingJump = false
    /// The Spaces whose pages are made besides the selected one: the one the
    /// pager rests on and, until it comes to rest, those a scroll passes.
    @State private var pageSpaceIDs: Set<UUID>
    /// Whether the pager was last seen at rest away from the selected Space.
    @State private var isAstray = false

    /// The Spaces in the order the strip runs along.
    private var strip: [SpaceModel] {
        guard let jumpOrder else { return spaces }
        let byID = Dictionary(spaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = jumpOrder.compactMap { byID[$0] }
        return ordered.count == spaces.count ? ordered : spaces
    }

    // MARK: - Initializers

    init(
        spaces: [SpaceModel],
        selectedSpaceID: UUID,
        isInteractionLocked: Bool = false,
        selectSpace: @escaping (UUID) -> UUID,
        @ViewBuilder content: @escaping (SpaceModel, Bool) -> Content
    ) {
        self.spaces = spaces
        self.selectedSpaceID = selectedSpaceID
        self.isInteractionLocked = isInteractionLocked
        self.selectSpace = selectSpace
        self.content = content
        _visibleSpaceID = State(initialValue: selectedSpaceID)
        _pageSpaceIDs = State(initialValue: [selectedSpaceID])
    }

    // MARK: - Actions - Presentation

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    // Every Space has its place, as wide as the pager, and
                    // only those on screen have a page in it. A lazy stack
                    // keeps a page it doesn't show at the width it last had,
                    // and one that changes with the window, as a sidebar does
                    // while a Duo folds, then puts all Spaces after it in the
                    // wrong place.
                    HStack(spacing: 0) {
                        ForEach(strip) { space in
                            // A Space keeps its page when it joins or leaves a group.
                            ZStack(alignment: .top) {
                                if space.id == selectedSpaceID || pageSpaceIDs.contains(space.id) {
                                    content(space, space.id == selectedSpaceID)
                                        .transition(.identity)
                                }
                            }
                            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
                            .id(space.id)
                            .allowsHitTesting(space.id == selectedSpaceID)
                            .accessibilityHidden(space.id != selectedSpaceID)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.never, axes: .horizontal)
                .scrollClipDisabled()
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $visibleSpaceID, anchor: .center)
                .scrollDisabled(isInteractionLocked)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    // At rest on the first Space the offset is the inset the
                    // system holds clear, as beside an iPhone's camera when it
                    // is on its side.
                    geometry.containerSize.width > 0
                        ? (geometry.contentOffset.x + geometry.contentInsets.leading) / geometry.containerSize.width : 0
                } action: { _, position in
                    let ids = strip.map(\.id)
                    progress.update(
                        position: position, pageWidth: viewport.size.width, ids: ids, presentation: presentation)
                    let passed = progress.spacesPassed(ids: ids)
                    if !passed.isSubset(of: pageSpaceIDs) { pageSpaceIDs.formUnion(passed) }
                    isAstray = progress.hasStrayed(from: selectedSpaceID, ids: ids)
                }
                // Put right only once the layout is through. A window changing
                // size passes through places like this and mostly settles by
                // itself, and an answer from within its layout would move the
                // pager again, the two taking turns without end.
                .task(id: Stray(isAstray: isAstray, selectedSpaceID: selectedSpaceID)) {
                    guard isAstray else { return }
                    await settle(using: proxy)
                    // However it ended, the next place away from the Space
                    // starts another try.
                    if !Task.isCancelled { isAstray = false }
                }
                .onScrollPhaseChange { _, phase in
                    progress.update(phase: phase, ids: strip.map(\.id), presentation: presentation)
                    guard phase == .idle else { return }
                    endJump()
                    if let visibleSpaceID { pageSpaceIDs = [visibleSpaceID] }
                    if progress.isPersonDriven {
                        commitVisibleSpace()
                    } else {
                        show(selectedSpaceID)
                    }
                }
                .onChange(of: selectedSpaceID) { _, spaceID in
                    show(spaceID)
                }
                .onChange(of: choiceInputs, initial: true) {
                    takeChoices()
                }
                .onDisappear {
                    presentation?.releaseChoices(from: choices)
                }
                .onChange(of: jumpOrder) { _, _ in
                    // The Space a jump reached stands elsewhere in the
                    // Spaces' own order, which the strip takes again here.
                    guard isEndingJump else { return }
                    isEndingJump = false
                    guard let visibleSpaceID else { return }
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { proxy.scrollTo(visibleSpaceID, anchor: .center) }
                }
                // A lock that catches the pager on its way takes it to the
                // selected Space. One at rest there stays as it is, for cards
                // that move under a finger lock it with every swipe.
                .onChange(of: isInteractionLocked) { _, _ in
                    guard !progress.rests(on: selectedSpaceID, ids: strip.map(\.id)) else { return }
                    recenter(using: proxy)
                }
                .onChange(of: spaces.map(BrowserSpaceRuntimeAssignment.init(space:))) {
                    recenter(using: proxy)
                }
                // The offset is kept in points and starts at the first Space:
                // a pager that appears at its full width, as the sidebar does
                // when the window moves to a larger display, or one given a
                // new width, would otherwise show another Space.
                .onChange(of: viewport.size.width, initial: true) {
                    recenter(using: proxy)
                }
            }
            // Rows go on beneath the chrome at the head and the foot, whose
            // safe-area insets still keep the first and the last tab reachable
            // between them. The pages beside this one stay out of sight.
            .mask {
                Rectangle()
                    .padding(.top, -viewport.safeAreaInsets.top)
                    .padding(.bottom, -viewport.safeAreaInsets.bottom)
            }
        }
    }

    // MARK: - Actions - Selection

    private var choiceInputs: ChoiceInputs {
        ChoiceInputs(
            presentation: presentation.map(ObjectIdentifier.init), spaceIDs: spaces.map(\.id),
            isInteractionLocked: isInteractionLocked, reduceMotion: reduceMotion)
    }

    /// Takes the Spaces the person chooses in the switcher, as this pager
    /// stands now.
    private func takeChoices() {
        choices.slideToSpace = { spaceID in slide(to: spaceID) }
        presentation?.takeChoices(from: choices)
    }

    /// Starts the slide to `spaceID`, a Space the person chose, which selects
    /// it once it comes to rest. False where the pager can't slide there, and
    /// the switcher selects the Space without it: with Reduce Motion on the
    /// pager doesn't scroll, so nothing would come to rest.
    private func slide(to spaceID: UUID) -> Bool {
        guard !isInteractionLocked, !reduceMotion, spaceID != visibleSpaceID,
            spaces.contains(where: { $0.id == spaceID })
        else { return false }
        progress.choose()
        show(spaceID)
        return true
    }

    private func commitVisibleSpace() {
        guard !isInteractionLocked, let spaceID = visibleSpaceID,
            spaces.contains(where: { $0.id == spaceID })
        else { return }
        let accepted = selectSpace(spaceID)
        if accepted != spaceID { visibleSpaceID = accepted }
    }

    private func show(_ spaceID: UUID) {
        guard visibleSpaceID != spaceID else { return }
        if !reduceMotion, let visibleSpaceID {
            // The Space on show keeps its place in the jump's order, so the
            // strip doesn't move until the scroll below begins. A neighbour
            // takes the Spaces' own order.
            let order = SpacePagerPresentation.jumpOrder(spaces, from: visibleSpaceID, to: spaceID, id: \.id)
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                jumpOrder = order?.map(\.id)
                pageSpaceIDs.formUnion([visibleSpaceID, spaceID])
            }
        } else {
            pageSpaceIDs = [spaceID]
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            visibleSpaceID = spaceID
        }
    }

    /// Puts the strip back in the Spaces' own order once a jump comes to
    /// rest.
    private func endJump() {
        guard jumpOrder != nil else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isEndingJump = true
            jumpOrder = nil
        }
    }

    /// Puts the pager back on the selected Space until it stays there.
    private func settle(using proxy: ScrollViewProxy) async {
        for _ in 0..<Self.settleLimit {
            guard progress.hasStrayed(from: selectedSpaceID, ids: strip.map(\.id)) else { return }
            recenter(using: proxy)
            do { try await Task.sleep(for: Self.settleInterval) } catch { return }
        }
    }

    /// Lines the pager up with the selected Space's leading edge. A pager
    /// changing width gives its Spaces the new one before it has it itself,
    /// and a Space centered in the old width stands half the difference off.
    private func recenter(using proxy: ScrollViewProxy) {
        guard spaces.contains(where: { $0.id == selectedSpaceID }) else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            jumpOrder = nil
            visibleSpaceID = selectedSpaceID
            proxy.scrollTo(selectedSpaceID, anchor: .leading)
        }
    }
}
