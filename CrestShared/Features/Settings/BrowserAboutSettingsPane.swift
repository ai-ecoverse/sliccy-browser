import SwiftUI

struct BrowserAboutSettingsPane: View {
    let browser: BrowserStore
    var buildInformation = BrowserAboutBuildInformation.current

    /// This build's release page, found when the pane appears, so What's New
    /// opens it in the Space and Settings it was chosen from.
    @State private var releasePage: BrowserReleasePage?

    var body: some View {
        BrowserSettingsCoreDestination(
            destination: .about, browser: browser,
            surfaces: BrowserSettingsSurfaceViews(
                linkLabel: supportLink,
                appIdentityView: AppIdentity(buildInformation: buildInformation),
                releaseNotesView: ReleaseNotes(buildInformation: buildInformation, releasePage: releasePage)
            )
        )
        .task { releasePage = await BrowserReleasePage.current() }
    }

    private func supportLink(_ item: SettingsItem, title: String) -> SupportLinkRow? {
        let links: [SettingsItem: (SupportLink, String)] = [
            .shareFeedback: (.feedback, "AboutReddit"),
            .reportIssue: (.issues, "AboutGitHub"),
            .viewRoadmap: (.roadmap, "AboutGitHub"),
        ]
        guard let (link, imageName) = links[item], let url = URL(string: link.url) else { return nil }
        return SupportLinkRow(url: url, title: title, imageName: imageName)
    }
}

extension BrowserAboutSettingsPane {
    struct SupportLinkRow: View {
        // MARK: - Variables

        let url: URL
        let title: String
        let imageName: String

        // MARK: - Actions - Drawing

        var body: some View {
            Link(destination: url) {
                BrowserAboutLinkLabel(title: Text(title), icon: Image(imageName).renderingMode(.original).resizable())
            }
            .buttonStyle(.plain)
        }
    }

    struct ReleaseNotes: View {
        // MARK: - Variables

        let buildInformation: BrowserAboutBuildInformation
        let releasePage: BrowserReleasePage?

        @Environment(\.browserOpenWebsite) private var openWebsite

        // MARK: - Actions - Drawing

        var body: some View {
            if let openWebsite, let releasePage {
                Button {
                    openWebsite(releasePage.url)
                } label: {
                    BrowserAboutLinkLabel(
                        title: Text("What's New in Crest \(buildInformation.version)"),
                        icon: Image(systemName: "sparkles")
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("about-whats-new-link")
            }
        }
    }

    struct AppIdentity: View {
        // MARK: - Static Variables

        /// The app icon's corner, as the icon's own rounding draws it at the
        /// size the pane shows it.
        private static let appIconCornerRadius: CGFloat = 13

        // MARK: - Variables

        let buildInformation: BrowserAboutBuildInformation

        // MARK: - Actions - Drawing

        var body: some View {
            Section { identity }
        }

        private var identity: some View {
            HStack(spacing: 14) {
                BrowserPlatformCurrentAppIcon()
                    .frame(width: 56, height: 56)
                    .clipShape(.rect(cornerRadius: Self.appIconCornerRadius))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                    Text(ProductIdentity.name)
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    // Selectable text is an AppKit view: a label with no value recurses when assistive apps read it.
                    Text("Version \(buildInformation.version) (\(buildInformation.build))")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .accessibilityLabel("Version")
                        .accessibilityValue(
                            Text(
                                "\(buildInformation.version), build \(buildInformation.build), bundle identifier: \(buildInformation.bundleIdentifier)"
                            )
                        )
                        .help(buildInformation.bundleIdentifier)
                }
            }
            .padding(.vertical, CrestSpacing.extraExtraSmall)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}

/// A row that leads to a page on the web: its icon, its title, and an arrow
/// that says it leaves Settings.
private struct BrowserAboutLinkLabel: View {
    let title: Text
    let icon: Image

    var body: some View {
        HStack(spacing: CrestSpacing.medium) {
            icon
                .scaledToFit()
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            title
                .foregroundStyle(.primary)
            Spacer(minLength: CrestSpacing.small)
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
