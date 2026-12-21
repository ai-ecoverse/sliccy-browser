import AppKit
import SwiftUI

/// Turns the DevTools port on or off, says how to reach it, which websites
/// may, and whether they may fetch from any site; and in a build that can
/// reach Sliccy, the launcher, whether it may.
struct BrowserDevToolsPortSection: View {
    @Environment(BrowserMacDevTools.self) private var devTools
    @State private var newOrigin = ""

    var body: some View {
        if let link = devTools.launcherLink {
            Section {
                Toggle("Connect to Sliccy", isOn: Binding(get: { link.isOn }, set: link.setOn))
                if let status = link.status {
                    Text(status.message).foregroundStyle(.secondary)
                }
            } footer: {
                CrestFormFootnote(
                    "Sliccy, and the programs on this Mac it lets in, can control your tabs, with your logins, until you turn this off."
                )
            }
        }
        Section {
            Toggle("DevTools Port", isOn: Binding(get: { devTools.isOn }, set: devTools.setOn))
            if let endpoint = devTools.endpoint {
                HStack {
                    Text(verbatim: endpoint.discoveryURL).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer()
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(endpoint.discoveryURL, forType: .string)
                    }
                }
            }
            if let failure = devTools.failure {
                Text(failure).foregroundStyle(.secondary)
            }
        } footer: {
            CrestFormFootnote(
                "Anything with this address, and allowed websites, can control your tabs, with your logins, until you turn this off."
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
                    .help("Remove \(origin)")
                }
            }
            HStack(spacing: CrestSettingRowMetrics.controlSpacing) {
                TextField("Website", text: $newOrigin, prompt: Text(verbatim: "https://example.com"))
                    .labelsHidden()
                    .textContentType(.URL)
                    .autocorrectionDisabled()
                    .onSubmit(addOrigin)
                Button("Add", action: addOrigin)
                    .disabled(newOrigin.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func addOrigin() {
        devTools.allow(newOrigin)
        newOrigin = ""
    }
}
