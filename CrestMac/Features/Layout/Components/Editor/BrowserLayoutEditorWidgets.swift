import SwiftUI

/// The Widgets piece down a wide side in the layout editor: the sidebar's
/// widget deck as the window draws it, holding what it shows now. While it
/// shows nothing, the editor draws a Now Playing card in its place, dimmed,
/// and says that the piece shows only while it has something.
struct BrowserLayoutEditorWidgets: View {
    // MARK: - Static Variables

    /// The deck the editor draws while no widget has anything to show, as the
    /// core lays out a page that plays.
    static let sample =
        (try? CrestCore.answer(
            SidebarWidgets(
                platform: .current, isPrivate: false, preferences: .default,
                media: [
                    SidebarWidgetMedia(
                        pageID: UUID(), document: "layout-editor-sample", ordinal: 0,
                        ownerTitle: String(localized: "Focus playlist"),
                        title: String(localized: "Deep Work, Side A"), artist: String(localized: "Lo-fi Radio"),
                        album: nil, playback: .playing, muted: false,
                        actions: [.pause, .previousTrack, .nextTrack], dismissed: false)
                ],
                update: nil, previousInsertions: [], selectedID: nil, requestedID: nil)))
        ?? SidebarWidgetDeck(cards: [], insertions: [], selectedID: nil)
    /// How much of the sample shows through.
    private static let sampleOpacity = 0.55

    // MARK: - Variables

    let tabs: BrowserSidebarWidgetTabs

    @Environment(\.browserSidebarWidgets) private var widgets

    /// What the window shows now, or nil while it shows nothing.
    private var live: SidebarWidgetDeck? { widgets.map(\.deck).flatMap { $0.cards.isEmpty ? nil : $0 } }

    private var source: BrowserSidebarWidgetSource {
        var source = tabs.source(of: widgets)
        source.acts = false
        return source
    }

    // MARK: - Actions - Presentation

    var body: some View {
        let live = live
        let showsCards = BrowserDeviceAppearanceStore.shared.widgetLook.showsCards
        if !showsCards, live == nil {
            // A field-tall face has no room for the note beside a sample, so
            // the field says it in place of one.
            emptyFace
        } else {
            deck(live ?? Self.sample, showsCards: showsCards, isSample: live == nil)
        }
    }

    /// The compact face's field while no widget has anything to show.
    private var emptyFace: some View {
        Label("Shows while it has something", systemImage: LayoutPieceKind.widgets.symbol)
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                CrestSurfaceLayer(
                    shape: RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)
                )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(LayoutPieceKind.widgets.title))
    }

    private func deck(_ deck: SidebarWidgetDeck, showsCards: Bool, isSample: Bool) -> some View {
        Group {
            if showsCards {
                BrowserSidebarWidgetDeck(deck: deck, source: source, cycle: { _ in })
            } else if let front = deck.cards.first(where: { $0.id == deck.selectedID }) {
                BrowserSidebarWidgetCompactFace(card: front, source: source)
            }
        }
        .opacity(isSample ? Self.sampleOpacity : 1)
        .overlay {
            if isSample {
                Text("Shows while it has something")
                    .modifier(BrowserLayoutEditorReadout())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(LayoutPieceKind.widgets.title))
    }
}
