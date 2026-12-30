import SwiftUI

/// What a row says at its end: where Return opens it while the person holds
/// modifier keys, else its command's keys, its kind in the blended
/// layout, or what activating it does.
struct BrowserCommandPaletteRowTrailing: View {
    let model: BrowserCommandPaletteModel
    let row: PaletteRow
    var isSelected = false
    var selectedOpening: PaletteOpening = .here
    var namesKind = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.browserCommandPaletteWordsActions) private var wordsActions
    @Environment(\.browserCommandPaletteShowsKeys) private var showsKeys

    @ViewBuilder
    var body: some View {
        Group {
            if isSelected, let title = selectedOpening.title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .transition(.blurReplace)
            } else if let caps = model.keyCaps(for: row) {
                if showsKeys {
                    CrestKeyCaps(caps: caps)
                } else {
                    Color.clear
                        .frame(width: 0, height: 0)
                        .accessibilityLabel(Text(verbatim: caps.spokenDescription(locale: locale)))
                }
            } else if namesKind {
                Text(row.kind.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let action = row.kind.action {
                if wordsActions {
                    Text(action)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Color.clear
                        .frame(width: 0, height: 0)
                        .accessibilityLabel(Text(action))
                }
            }
        }
        .animation(CrestMotion.paletteOpening.unlessReducingMotion(reduceMotion), value: selectedOpening)
    }
}

#if DEBUG
    #Preview("Command shortcut") {
        BrowserCommandPaletteRowTrailing(
            model: BrowserCommandPalettePreviewFixture.model(query: "swift"),
            row: BrowserCommandPalettePreviewFixture.commandRow
        ).padding()
    }
#endif
