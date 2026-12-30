import SwiftUI

/// The Space's name and identity, the disclosure that opens its saved tabs,
/// and the menu of everything the shell can do to it.
///
/// One header for both shells. What used to be two files differing in a
/// handful of sizes is now one anatomy resolved from
/// `BrowserInteractionCapabilities`: the geometry comes from a metrics profile
/// and the menu from the core.
struct BrowserSpaceHeader: View {
    let space: BrowserSpaceIdentity
    @Binding var isSavedTabsExpanded: Bool
    let capabilities: BrowserInteractionCapabilities
    let tabActions: BrowserSidebarTabActions
    /// Toggles live expansion when the header renders a retained page value.
    let toggleSavedTabsLive: (() -> Void)?
    /// Opens saved passwords over the sidebar, where the shell shows them so.
    let showPasswords: (() -> Void)?
    /// What takes the title's place while the Space's rows are picked in a mode
    /// of their own, or nil while they open.
    let picking: BrowserSpaceHeaderPicking?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.spaceIconTakesTextColor) private var iconTakesTextColor

    init(
        space: some BrowserSpaceIdentifying, isSavedTabsExpanded: Binding<Bool>,
        capabilities: BrowserInteractionCapabilities, tabActions: BrowserSidebarTabActions,
        toggleSavedTabsLive: (() -> Void)? = nil, showPasswords: (() -> Void)? = nil,
        picking: BrowserSpaceHeaderPicking? = nil
    ) {
        self.space = space.identity
        _isSavedTabsExpanded = isSavedTabsExpanded
        self.capabilities = capabilities
        self.tabActions = tabActions
        self.toggleSavedTabsLive = toggleSavedTabsLive
        self.showPasswords = showPasswords
        self.picking = picking
    }

    var body: some View {
        heightConstrained(
            HStack(spacing: 0) {
                if let picking {
                    BrowserSpaceHeaderPickingRow(
                        space: space, picking: picking, iconSize: iconSize, titleSpacing: titleSpacing,
                        titleFont: titleFont
                    )
                    .transition(.opacity)
                } else {
                    title

                    BrowserSpaceHeaderActionsMenu(
                        tabActions: tabActions, metrics: metrics, showPasswords: showPasswords)
                }
            }
            .padding(.leading, leadingInset)
            .padding(.trailing, CrestSpacing.extraSmall)
        )
        .crestHoverSurface(
            cornerRadius: CrestRadius.compact
        )
        .padding(.horizontal, CrestSpacing.small)
    }

    /// The Space's name, which opens and closes the saved tabs.
    private var title: some View {
        Button(action: toggleSavedTabs) { titleLabel }
            .buttonStyle(.crestDisclosure)
            .accessibilityLabel("\(space.name) saved tabs")
            .accessibilityValue(isSavedTabsExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint(
                isSavedTabsExpanded
                    ? "Collapses saved tabs"
                    : "Expands saved tabs"
            )
    }

    private var titleLabel: some View {
        HStack(spacing: titleSpacing) {
            identity

            Text(space.name)
                .font(titleFont)
                .foregroundStyle(.primary)
                .lineLimit(1)

            if space.requiresAuthentication {
                Image(systemName: "lock.fill")
                    .font(.caption2.weight(.bold))
                    .accessibilityLabel("Private Space")
            }

            Spacer(minLength: CrestSpacing.small)
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: metrics.contentMaxHeight,
            alignment: .leading
        )
        .contentShape(.rect)
    }

    /// The Space's crest, swapped for a chevron that turns as the saved tabs
    /// close and open — the two share one slot so the title never shifts
    /// sideways as the section opens.
    private var identity: some View {
        CrestDisclosureIcon(isCollapsed: !isSavedTabsExpanded, glyphSize: metrics.disclosureGlyphSize) {
            BrowserSpaceIdentityIcon(identity: space, size: iconSize, takesTextColor: iconTakesTextColor)
        }
        .frame(width: iconSize, height: iconSize)
    }

    // MARK: - Actions - Lining up with the tab rows

    /// How much the person's tab size grows the crest and name, as it grows
    /// a tab's icon and title, where the header lines up with the tab rows.
    private var contentScale: CGFloat {
        guard metrics.linesUpWithTabRows else { return 1 }
        return BrowserSidebarDensity(BrowserDeviceAppearanceStore.shared.tabSize).contentScale
    }

    private var iconSize: CGFloat {
        metrics.iconSize * contentScale
    }

    /// How far the crest reaches past a tab's icon on either side, centred on
    /// the same column.
    private var crestOverhang: CGFloat {
        (iconSize - TabFaviconMetrics.defaultSize * contentScale) / 2
    }

    private var leadingInset: CGFloat {
        guard metrics.linesUpWithTabRows else { return CrestSpacing.small }
        return capabilities.tabRowMetrics.contentLeadingInset - crestOverhang
    }

    private var titleSpacing: CGFloat {
        guard metrics.linesUpWithTabRows else { return CrestSpacing.small }
        return BrowserSpaceHeaderMetrics.tabTitleSpacing - crestOverhang
    }

    /// The Space's name as a heading over its tabs: a step larger than their
    /// titles, and heavier.
    private var titleFont: Font {
        guard metrics.linesUpWithTabRows else { return .callout.weight(.semibold) }
        return .system(
            size: (BrowserSidebarDensity.bodySize(touch: false) + 1) * contentScale, weight: .semibold)
    }

    /// A fixed band where the shell holds every row to one height, and a floor
    /// where the row is allowed to grow with its label instead. Either way the
    /// header is as tall as a tab row at the person's tab size.
    @ViewBuilder
    private func heightConstrained(_ content: some View) -> some View {
        if metrics.fillsRowHeight {
            content.frame(height: rowHeight)
        } else {
            content.frame(minHeight: rowHeight)
        }
    }

    private var rowHeight: CGFloat {
        capabilities.tabRowHeight(
            tabScale: BrowserDeviceAppearanceStore.shared.tabSize, dynamicTypeSize: dynamicTypeSize)
    }

    private var metrics: BrowserSpaceHeaderMetrics {
        capabilities.spaceHeaderMetrics
    }

    private func toggleSavedTabs() {
        withAnimation(
            CrestMotion.disclosure.unlessReducingMotion(reduceMotion)
        ) {
            if let toggleSavedTabsLive {
                toggleSavedTabsLive()
            } else {
                isSavedTabsExpanded.toggle()
            }
        }
    }
}

#if DEBUG
    #Preview("Saved tabs header") {
        @Previewable @State var expanded = true
        if let context = BrowserTabPreviewFixture.context {
            BrowserSpaceHeader(
                space: BrowserSpaceBrandingPreviewFixture.simpleSpace, isSavedTabsExpanded: $expanded,
                capabilities: context.capabilities, tabActions: context.tabActions
            )
            .padding().frame(width: 320)
        }
    }
#endif
