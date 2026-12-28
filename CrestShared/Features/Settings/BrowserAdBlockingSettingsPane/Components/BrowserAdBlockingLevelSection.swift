import SwiftUI

/// The level ad blocking blocks at: Off, Balanced or Strict, each of which
/// sets the filter lists below to what it turns on. Once the person turns a
/// list against the level, the row says "Customized", and its reset restores
/// the level's lists.
struct BrowserAdBlockingLevelSection: View {
    let core: CrestCore
    let errorDescription: String?
    /// The section's heading, where a page shows it apart from other
    /// settings, as setup does.
    var title: LocalizedStringKey? = nil

    var body: some View {
        let lists = core.state.filterLists
        Section {
            CrestCustomizedChoiceRow(
                title: "Blocking", setting: restore(lists), note: Text("Customized"),
                isCustomized: lists.isCustomized
            ) {
                Picker("Blocking", selection: level) {
                    ForEach(ContentBlockingLevel.all, id: \.self) { level in
                        Text(level.title).tag(level)
                    }
                }
                .accessibilityValue(
                    lists.isCustomized
                        ? Text("\(Text(lists.level.title)), customized") : Text(lists.level.title)
                )
                .accessibilityIdentifier("ad-blocking-level")
            }
            if lists.level.blocksContent, let errorDescription {
                Label(errorDescription, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(CrestColor.warning)
            }
        } header: {
            if let title {
                CrestSettingsSectionHeading(title: title)
            }
        } footer: {
            Text(lists.level.summary)
        }
    }

    private var level: Binding<ContentBlockingLevel> {
        Binding {
            core.state.filterLists.level
        } set: { level in
            _ = try? core.send(SetContentBlockingLevel(level: level))
        }
    }

    /// Choosing the level in force again restores its lists.
    private func restore(_ lists: FilterLists) -> CrestResettableSetting {
        CrestResettableSetting(title: "Blocking", isDefault: !lists.isCustomized) {
            _ = try? core.send(SetContentBlockingLevel(level: lists.level))
        }
    }
}
