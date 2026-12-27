import SwiftUI

/// The actions in the editor's tray, by section: those a search finds of the
/// ones a pop-up lists, each section's title staying in view while its tiles
/// go under it. Only the tiles in view are made.
struct BrowserLayoutEditorActions: View {
    // MARK: - Static Variables

    /// How wide the search stands.
    private static let searchWidth: CGFloat = 220
    /// How tall the room of a search that finds nothing stands.
    private static let emptyHeight: CGFloat = 48

    /// How tall the strip a section's title stands in is, the title at its foot.
    private static let titleHeight: CGFloat = 28

    // MARK: - Variables

    @Bindable var session: BrowserLayoutEditorSession
    let takesChanges: Bool
    /// How many tiles stand across, and the room between them.
    let columns: Int
    let spacing: CGFloat

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small + 2) {
            HStack(spacing: CrestSpacing.medium) {
                Text("Actions").crestCapsLabel()
                Spacer(minLength: 0)
                shelfPicker
                CrestSearchField("Search Actions", text: $session.actionSearch)
                    .frame(maxWidth: Self.searchWidth)
            }
            let sections = session.actionShelf.lists(session.actions(matching: session.actionSearch))
            if sections.isEmpty {
                Text("No Actions Found")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: Self.emptyHeight)
            } else {
                tiles(sections)
            }
        }
    }

    /// All Actions, those in this layout, or one section's.
    private var shelfPicker: some View {
        Menu {
            Picker("Show", selection: $session.actionShelf) {
                shelfLabel(.all).tag(BrowserLayoutActionShelf.all)
                shelfLabel(.placed).tag(BrowserLayoutActionShelf.placed)
                Divider()
                ForEach(session.actions(matching: "").map(\.section)) { section in
                    shelfLabel(.section(section)).tag(BrowserLayoutActionShelf.section(section))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .crestMenuActionLabelStyle()
        } label: {
            HStack(spacing: CrestSpacing.small) {
                shelfLabel(session.actionShelf)
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, CrestFieldMetrics.horizontalPadding)
            // As tall and as round as the search beside it, which the
            // system's own pop-up is not.
            .frame(height: CrestFieldMetrics.pointerSearchHeight)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: nil, cornerRadius: CrestFieldMetrics.cornerRadius, restsOnMaterial: true)
        )
        .fixedSize()
        .accessibilityLabel(Text("Show"))
        .accessibilityValue(Text(session.actionShelf.title))
    }

    private func shelfLabel(_ shelf: BrowserLayoutActionShelf) -> some View {
        Label(String(localized: shelf.title), systemImage: shelf.symbol)
    }

    private func tiles(_ sections: [LayoutActionSection]) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns),
            alignment: .leading, spacing: spacing, pinnedViews: .sectionHeaders
        ) {
            ForEach(sections, id: \.section) { section in
                Section {
                    ForEach(section.actions, id: \.command) { offer in
                        BrowserLayoutEditorActionTile(
                            offer: offer, session: session, takesChanges: takesChanges, titleHeight: Self.titleHeight)
                    }
                } header: {
                    title(of: section.section)
                }
            }
        }
    }

    /// A section's title, as the components' groups have theirs. Its strip is
    /// empty canvas, so a press there never reaches a tile that went under it.
    private func title(of section: CommandSection) -> some View {
        Text(section.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: Self.titleHeight, alignment: .bottomLeading)
            .accessibilityAddTraits(.isHeader)
            .background { BrowserLayoutEditorEmptyCanvas(session: session) }
    }
}
