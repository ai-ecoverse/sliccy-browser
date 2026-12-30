import SwiftUI

/// The one control a tab row carries: close for a tab that belongs to the
/// session, unload for one that outlives it and only has a page to put away.
///
/// Once a saved tab is unloaded, its row offers to delete it instead, unless
/// unloaded saved tabs stay as they are.
///
/// On a pointer row the control covers the title on hover. A touch row
/// always keeps a separate place for the control, except a part of a split's
/// one row, which has it only on the shown tab and offers it to VoiceOver on
/// the rest. While the sidebar picks, the row's circle stands there instead,
/// one for a whole split.
struct BrowserSidebarTabTrailingControl: ViewModifier {
    // MARK: - Static Variables

    /// How long the delete control waits after this row unloads its tab,
    /// longer than a double click takes, so the second click of a double
    /// click on unload never deletes the tab.
    private static let deleteHold = Duration.milliseconds(600)

    // MARK: - Variables

    let configuration: BrowserSidebarTabRowConfiguration
    @Binding var isHovering: Bool
    let isRenaming: Bool

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlEnabled

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        let metrics = configuration.trailingControlMetrics
        let reveal = isRevealed
        let held =
            reveal && configuration.tab.placement == .saved && !configuration.isLoaded
            && sidebarInteraction.holdsDelete(of: configuration.tab.id)
        let visible = reveal && !held && hasControl
        let isPicking = configuration.context.isPicking
        if metrics.isAlwaysVisible {
            HStack(spacing: configuration.metrics.contentSpacing) {
                content
                    .accessibilityActions {
                        if visible, !isPicking, !configuration.showsTrailingControl,
                            configuration.isAvailableForDisplay
                        {
                            leftOutAction
                        }
                    }
                if isPicking {
                    if !configuration.isSplitGroupMember {
                        BrowserTabPickButton(item: .tab(configuration.tab.id), context: configuration.context)
                    }
                } else if configuration.showsTrailingControl {
                    control(isVisible: visible)
                }
            }
        } else {
            content
                .modifier(BrowserSidebarTrailingControlClearance(width: metrics.controlSize.width, isActive: visible))
                .overlay(alignment: .trailing) {
                    if visible {
                        control(isVisible: true)
                    } else if held {
                        // A second click on Unload must not reopen the tab underneath.
                        Color.clear
                            .frame(width: metrics.controlSize.width, height: metrics.controlSize.height)
                            .contentShape(.rect)
                            .onTapGesture {}
                            .accessibilityHidden(true)
                    }
                }
        }
    }

    @ViewBuilder
    private func control(isVisible: Bool) -> some View {
        if configuration.tab.placement == .saved {
            if offersDelete {
                BrowserSidebarTabDeleteButton(
                    configuration: configuration,
                    isVisible: isVisible,
                    delete: delete
                )
            } else {
                BrowserSidebarTabUnloadButton(
                    configuration: configuration,
                    isVisible: isVisible,
                    unload: unload
                )
            }
        } else {
            BrowserSidebarTabCloseButton(
                configuration: configuration,
                isVisible: isVisible,
                close: close
            )
        }
    }

    /// The control as a named action, for a part of a split's one row that
    /// has no room for it or whose tab the window does not show.
    @ViewBuilder
    private var leftOutAction: some View {
        if configuration.tab.placement == .saved {
            if offersDelete {
                Button("Delete Tab", action: delete)
            } else {
                Button("Unload Tab", action: unload)
            }
        } else {
            Button("Close Tab", action: close)
        }
    }

    /// Assistive technologies can reach the action without a pointer. On
    /// pointer rows the rename field keeps its whole width while editing.
    private var isRevealed: Bool {
        let metrics = configuration.trailingControlMetrics
        if isRenaming { return metrics.isAlwaysVisible }
        return metrics.isRevealed(isHovering: isHovering) || isVoiceOverEnabled || isSwitchControlEnabled
    }

    private var hasControl: Bool {
        guard configuration.tab.placement == .saved else { return configuration.canClose }
        return configuration.isLoaded || offersDelete
    }

    /// Whether the row offers to delete its saved tab: once the tab is
    /// unloaded, unless unloaded saved tabs stay as they are.
    private var offersDelete: Bool {
        !configuration.isLoaded && !BrowserAppPreferenceStore.shared.unloadedSavedTabsStay
    }

    // MARK: - Actions - Putting Away

    private func close() {
        configuration.context.closeTab(configuration.tab.id, matching: configuration.assignment)
    }

    /// Unloads the tab, and keeps the delete control away for a moment after.
    private func unload() {
        guard configuration.isCurrentAndUnlocked else { return }
        configuration.context.unload(configuration.tab.id)
        sidebarInteraction.holdDelete(of: configuration.tab.id, for: Self.deleteHold)
    }

    private func delete() {
        guard configuration.isCurrentAndUnlocked else { return }
        configuration.browser.deleteTab(configuration.tab.id, matching: configuration.assignment)
    }
}

private struct BrowserSidebarTabCloseButton: View {
    @Environment(CrestCore.self) private var core: CrestCore?
    @Environment(\.closeTabKeysCloseShownTab) private var keysCloseShownTab
    let configuration: BrowserSidebarTabRowConfiguration
    let isVisible: Bool
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            BrowserSidebarTabTrailingControlLabel(
                systemName: "xmark",
                metrics: metrics
            )
        }
        .modifier(BrowserSidebarTabTrailingControlStyle(metrics: metrics))
        .contentShape(.rect)
        .foregroundStyle(Color.primary)
        .opacity(
            isVisible
                ? metrics.closeOpacity(isSelected: configuration.isSelected)
                : 0
        )
        .disabled(!configuration.canClose || !configuration.isAvailableForDisplay)
        .allowsHitTesting(isVisible)
        .commandHelp(
            configuration.isSelected && keysCloseShownTab ? .closeTabOrWindow : nil,
            titled: String(localized: "Close Tab")
        )
        .accessibilityLabel("Close \(configuration.tab.shownTitle(in: configuration.isLoaded ? core?.state : nil))")
        #if os(macOS)
            .modifier(
                BrowserPlatformTabSelectionControl(
                    assignment: configuration.assignment,
                    isEnabled: isVisible && configuration.canClose && configuration.isAvailableForDisplay
                        && configuration.capabilities.allowsMultiSelection)
            )
        #endif
    }

    private var metrics: BrowserTabTrailingControlMetrics {
        configuration.trailingControlMetrics
    }
}

private struct BrowserSidebarTabUnloadButton: View {
    @Environment(CrestCore.self) private var core: CrestCore?
    let configuration: BrowserSidebarTabRowConfiguration
    let isVisible: Bool
    let unload: () -> Void

    var body: some View {
        Button(action: unload) {
            BrowserSidebarTabTrailingControlLabel(
                systemName: "minus",
                metrics: metrics
            )
        }
        .modifier(BrowserSidebarTabTrailingControlStyle(metrics: metrics))
        .contentShape(.rect)
        .opacity(isVisible ? 1 : 0)
        .disabled(!configuration.isLoaded || !configuration.isAvailableForDisplay)
        .allowsHitTesting(isVisible)
        .accessibilityLabel("Unload \(configuration.tab.shownTitle(in: configuration.isLoaded ? core?.state : nil))")
        .help("Unload Tab")
    }

    private var metrics: BrowserTabTrailingControlMetrics {
        configuration.trailingControlMetrics
    }
}

private struct BrowserSidebarTabDeleteButton: View {
    let configuration: BrowserSidebarTabRowConfiguration
    let isVisible: Bool
    let delete: () -> Void

    var body: some View {
        Button(action: delete) {
            BrowserSidebarTabTrailingControlLabel(
                systemName: "xmark",
                metrics: metrics
            )
        }
        .modifier(BrowserSidebarTabTrailingControlStyle(metrics: metrics))
        .contentShape(.rect)
        .opacity(
            isVisible
                ? metrics.closeOpacity(isSelected: configuration.isSelected)
                : 0
        )
        .disabled(!configuration.isAvailableForDisplay)
        .allowsHitTesting(isVisible)
        .accessibilityLabel("Delete \(configuration.tab.shownTitle(in: nil))")
        .help("Delete Tab")
    }

    private var metrics: BrowserTabTrailingControlMetrics {
        configuration.trailingControlMetrics
    }
}

/// A trailing control's glyph in its hit target, for a tab row or a folder header.
struct BrowserSidebarTabTrailingControlLabel: View {
    let systemName: String
    let metrics: BrowserTabTrailingControlMetrics

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: metrics.glyphSize, weight: metrics.glyphWeight))
            .frame(
                width: metrics.controlSize.width,
                height: metrics.controlSize.height
            )
            .contentShape(.rect)
    }
}

/// The chrome's hover-and-press treatment where a pointer can earn it, and a
/// plain button where nothing can.
struct BrowserSidebarTabTrailingControlStyle: ViewModifier {
    let metrics: BrowserTabTrailingControlMetrics

    @ViewBuilder
    func body(content: Content) -> some View {
        if metrics.usesChromeControlStyle {
            content.buttonStyle(
                CrestChromeButtonStyle(controlSize: metrics.controlSize)
            )
        } else {
            content.buttonStyle(.plain)
        }
    }
}
