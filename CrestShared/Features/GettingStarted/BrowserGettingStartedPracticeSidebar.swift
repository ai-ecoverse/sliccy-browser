import SwiftUI

/// The app's real tab rows and actions, bound only to the in-memory practice store.
struct BrowserGettingStartedPracticeSidebar: View {
    let practice: BrowserGettingStartedPractice
    let capabilities: BrowserInteractionCapabilities

    var body: some View {
        let space = practice.space
        return ScrollView {
            VStack(alignment: .leading, spacing: CrestSpacing.medium) {
                HStack(spacing: 9) {
                    BrowserSpaceCrestIcon(look: space.chosen, size: 30)
                    VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                        Text("Practice").font(CrestTypography.sans(14, weight: .semibold))
                        Text("Your example Space").font(CrestTypography.sans(10)).foregroundStyle(.secondary)
                    }
                    if capabilities.supportsTouch {
                        Spacer()
                        Menu {
                            Group {
                                Button("New Tab", systemImage: "plus", action: practice.openExampleTab)
                                Button("New Folder", systemImage: "folder.badge.plus") {
                                    practice.perform(.addFolder)
                                }
                                Button(BrowserCommand.clearOtherTabs) {
                                    _ = practice.tabActions.clearCurrentTabs(keepingShownTab: true)
                                }
                                Button(BrowserCommand.clearAllTabs) {
                                    _ = practice.tabActions.clearCurrentTabs(keepingShownTab: false)
                                }
                            }
                            .crestMenuActionLabelStyle()
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Practice Space actions")
                    }
                }.padding(.horizontal, 10).padding(.top, CrestSpacing.medium)
                if let context = practice.listContext(capabilities: capabilities) {
                    BrowserPinnedTabsDropSection(context: context)
                    Text("Saved").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(
                        .horizontal, 14)
                    BrowserSidebarTabList(
                        context: context, alwaysShowsSavedTabs: true, showsClearAction: true,
                        sectionSpacing: CrestSpacing.medium, openNewTab: practice.openExampleTab)
                }
            }.padding(CrestSpacing.small)
        }
        .environment(practice.sidebarInteraction)
        // The window's keys act on its own tabs, never on the practice ones.
        .environment(\.commandKeysActHere, false)
        .browserNativeScrollState(practice.sidebarScroll)
        .scrollIndicators(.automatic)
        .background(CrestBrandTheme.surface)
    }
}
