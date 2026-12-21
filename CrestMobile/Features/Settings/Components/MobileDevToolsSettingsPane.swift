import SwiftUI

/// Turns the DevTools port on or off, says which websites may use it, and
/// whether they may fetch from any site; and lists the page tools the
/// person let shortcuts use.
struct MobileDevToolsSettingsPane: View {
    let core: CrestCore
    @Environment(MobileBrowserDevTools.self) private var devTools
    @State private var newOrigin = ""

    var body: some View {
        BrowserSettingsPane(.agents) {
            Section {
                Toggle("DevTools Port", isOn: Binding(get: { devTools.isOn }, set: devTools.setOn))
                if let endpoint = devTools.endpoint {
                    LabeledContent("Port", value: String(endpoint.port))
                }
                if let failure = devTools.failure {
                    Text(failure)
                        .font(CrestTypography.metadata)
                        .foregroundStyle(CrestColor.textSecondary)
                }
            } footer: {
                CrestFormFootnote(
                    "Allowed websites can control your open tabs, with your logins, until you turn this off."
                )
            }
            Section {
                Toggle(
                    "Let allowed websites reach any site",
                    isOn: Binding(get: { devTools.reachesAnySite }, set: devTools.setReachesAnySite))
            } footer: {
                CrestFormFootnote(
                    "Allowed websites, and no others, can fetch from sites that don’t allow it (CORS), without your logins."
                )
            }
            Section("Allowed Websites") {
                ForEach(devTools.allowedOrigins, id: \.self) { origin in
                    HStack {
                        Text(verbatim: origin)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            devTools.disallow(origin)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(CrestChromeButtonStyle())
                        .accessibilityLabel("Remove \(origin)")
                    }
                }
                HStack(spacing: CrestSettingRowMetrics.controlSpacing) {
                    TextField("Website", text: $newOrigin, prompt: Text(verbatim: "https://example.com"))
                        .labelsHidden()
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit(addOrigin)
                    Button("Add", action: addOrigin)
                        .disabled(newOrigin.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            BrowserAutomationToolsSection(core: core)
        }
    }

    private func addOrigin() {
        devTools.allow(newOrigin)
        newOrigin = ""
    }
}
