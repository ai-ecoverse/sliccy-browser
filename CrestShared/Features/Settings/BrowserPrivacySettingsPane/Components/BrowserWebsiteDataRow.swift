import SwiftUI

/// One site that keeps data in a Space: its name, what it keeps, and Remove.
struct BrowserWebsiteDataRow: View {
    let site: StoredSite
    let list: BrowserWebsiteDataList
    let remove: () -> Void

    var body: some View {
        HStack(spacing: CrestFormRowMetrics.contentSpacing) {
            VStack(alignment: .leading, spacing: CrestFormRowMetrics.titleSpacing) {
                Text(site.site)
                    .lineLimit(1)
                Text(kinds)
                    .font(CrestTypography.metadata)
                    .foregroundStyle(CrestColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: CrestSpacing.small)
            Button("Remove", action: remove)
                .disabled(list.isRemoving)
                .accessibilityLabel("Remove data for \(site.site)")
        }
        .crestFormRowButtons()
        .frame(minHeight: CrestFormRowMetrics.minimumHeight)
        .contextMenu {
            // The list removes it, so it can show the sites again once it is done.
            CoreMenuAnswerRows(core: list.core, question: list.menu(of: site), choose: { _ in remove() })
        }
    }

    /// What the site keeps, as a list a person reads.
    private var kinds: String {
        site.kinds.map { String(localized: $0.title) }.formatted(.list(type: .and))
    }
}
