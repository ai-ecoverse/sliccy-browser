import SwiftUI

struct BrowserSitePermissionRecordRow: View {
    let record: SitePermissionRecordState
    let permissionCenter: BrowserSitePermissionCenter

    var body: some View {
        HStack(spacing: CrestFormRowMetrics.contentSpacing) {
            Image(systemName: record.permission.symbol)
                .frame(width: BrowserPrivacySettingsLayout.permissionIconWidth)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: CrestFormRowMetrics.titleSpacing) {
                Text(record.siteName)
                    .lineLimit(1)
                Text(record.displayLabel)
                    .font(CrestTypography.metadata)
                    .foregroundStyle(CrestColor.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: CrestSpacing.small)

            Menu(record.decision.title) {
                CoreMenuAnswerRows(
                    core: permissionCenter.core,
                    question: SitePermissionRecordMenu(spaceID: record.spaceID, recordID: record.id),
                    choose: { permissionCenter.core.choose($0) })
            }
            .labelStyle(.titleAndIcon)
            #if os(macOS)
                .menuStyle(.borderlessButton)
                .fixedSize()
            #endif
            .accessibilityLabel(
                "\(record.displayLabel) for \(record.siteName)"
            )
            .accessibilityValue(Text(record.decision.title))
        }
        .frame(minHeight: CrestFormRowMetrics.minimumHeight)
    }
}
