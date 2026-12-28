import SwiftUI

/// Has the Space's heading turn into a place to save a tab while one is
/// carried and the person has the saved tabs closed, so the list shows none to
/// drop it among. It takes the heading's own room, so no card moves as it comes
/// and goes.
struct MobileSaveDropPlace: ViewModifier {
    // MARK: - Variables

    let space: SpaceModel

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOffered: Bool {
        !space.settings.isSavedTabsExpanded && sidebarInteraction.carriesUnsaved(of: space)
    }

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let isOffered = isOffered
        content
            .opacity(isOffered ? 0 : 1)
            .overlay {
                if isOffered {
                    place
                        .transition(.opacity)
                }
            }
            .animation(CrestMotion.dragSource.unlessReducingMotion(reduceMotion), value: isOffered)
    }

    private var place: some View {
        let isAimed = sidebarInteraction.sidebarReorderState.picture.aimsAtSaving
        let radius = BrowserSidebarMetrics.layerCornerRadius()
        return Label {
            Text("Drop here to save", comment: "Where a tab dropped on the Space's heading is saved.")
        } icon: {
            Image(systemName: isAimed ? "bookmark.fill" : "bookmark")
        }
        .font(CrestTypography.label)
        .foregroundStyle(isAimed ? .primary : .secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, CrestSpacing.medium)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            BrowserPinnedTabPlace(cornerRadius: radius, isOpen: true)
        }
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.primary.opacity(isAimed ? CrestOpacity.selection : 0))
        }
        .browserSidebarReorderZone(.saved, state: sidebarInteraction.sidebarReorderState)
        .padding(.horizontal, BrowserSidebarMetrics.layerInset)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isAimed)
        .accessibilityHidden(true)
    }
}
