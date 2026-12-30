import SwiftUI

struct BrowserSitePermissionRow: View {
    /// The column every permission's symbol is centered in, so their titles
    /// start in one line.
    private static let symbolWidth: CGFloat = 16

    let permission: SitePermission
    let origin: SiteOrigin
    let spaceID: UUID
    let permissionCenter: BrowserSitePermissionCenter

    var body: some View {
        HStack(spacing: CrestSpacing.small) {
            Label {
                Text(permission.title)
            } icon: {
                Image(systemName: permission.symbol).frame(width: Self.symbolWidth)
            }
            .font(.caption)
            Spacer(minLength: CrestSpacing.small)
            Menu(permission.title(for: currentDecision)) {
                CoreMenuAnswerRows(
                    core: permissionCenter.core,
                    question: SitePermissionMenu(spaceID: spaceID, origin: origin, permission: permission),
                    choose: { permissionCenter.core.choose($0) })
            }
            .menuStyle(.borderlessButton)
            .labelStyle(.titleAndIcon)
            .fixedSize()
        }
    }

    private var currentDecision: SitePermissionDecision {
        permissionCenter.decision(
            for: permission,
            origin: origin,
            in: spaceID
        )
    }
}
