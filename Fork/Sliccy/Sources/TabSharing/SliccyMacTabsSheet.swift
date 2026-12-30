#if SLICCY
    import SwiftUI

    /// The tabs Sliccy shares from the SLICC instances on each Mac, one section
    /// per instance. A tab opens in the Space this window shows; Open All
    /// brings an instance's tabs into it at once.
    struct SliccyMacTabsSheet: View {
        // MARK: - Variables

        let browser: BrowserStore
        var sharing = SliccyTabSharing.shared

        @Environment(\.dismiss) private var dismiss

        // MARK: - Actions - Drawing

        var body: some View {
            NavigationStack {
                List {
                    if sharing.macs.isEmpty {
                        Text(
                            "Open Sliccy on your Mac and connect a SLICC instance. The tabs Sliccy lists for it appear here."
                        )
                        .foregroundStyle(.secondary)
                    }
                    ForEach(sharing.macs) { mac in
                        ForEach(mac.groups.filter { !$0.tabs.isEmpty }) { group in
                            Section {
                                ForEach(group.tabs) { tab in
                                    Button {
                                        open([tab])
                                    } label: {
                                        SliccyMacTabRow(tab: tab)
                                    }
                                    .buttonStyle(.crestFormRow)
                                }
                            } header: {
                                HStack {
                                    Text("\(group.name) · \(mac.name)")
                                    Spacer()
                                    if group.tabs.count > 1 {
                                        Button("Open All") { open(group.tabs) }
                                            .font(.footnote.weight(.semibold))
                                    }
                                }
                            }
                        }
                    }
                    if let failure = sharing.failure {
                        Text(failure).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                #if os(macOS)
                    .navigationTitle("Tabs from SLICC")
                #else
                    .navigationTitle("Tabs on Your Mac")
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .refreshable { await sharing.sync() }
            }
            #if os(macOS)
                // A Mac's sheet takes the size of its content, and a list has none.
                .frame(width: 420, height: 440)
            #endif
            .task { await sharing.sync() }
        }

        // MARK: - Actions - Opening

        /// Opens `tabs` in the Space this window shows: one in front, several
        /// behind the tab shown.
        private func open(_ tabs: [SliccySharedTab]) {
            guard let space = browser.shownSpace else { return }
            let urls = tabs.compactMap { URL(string: $0.url) }
            if urls.count == 1, let url = urls.first {
                browser.openAddress(url, in: space.id)
            } else {
                for url in urls { browser.openBackgroundTab(url: url, in: space.id) }
            }
            dismiss()
        }
    }

    /// One tab of a Mac: its title, then its site.
    private struct SliccyMacTabRow: View {
        let tab: SliccySharedTab

        var body: some View {
            VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
                Text(tab.title.isEmpty ? host : tab.title)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(host)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private var host: String { URL(string: tab.url)?.host() ?? tab.url }
    }
#endif
