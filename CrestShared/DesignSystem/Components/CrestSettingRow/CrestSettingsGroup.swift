import SwiftUI

/// A titled group of settings that can put everything it holds back at once.
///
/// The group stays a native `Section` so the platform's own grouped form draws
/// the box and its insets. One quiet Reset sits on the header's trailing edge.
/// The Reset keeps its place whether or not it is showing, so a header never
/// changes height and the boxes below it never move. At accessibility text
/// sizes it comes and goes on a line of its own under the title.
struct CrestSettingsGroup<Preview: View, Content: View>: View {
    private let title: LocalizedStringKey
    private let settings: [CrestResettableSetting]
    private let footnote: LocalizedStringKey?
    private let preview: Preview
    private let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    init(
        _ title: LocalizedStringKey,
        settings: [CrestResettableSetting] = [],
        footnote: LocalizedStringKey? = nil,
        @ViewBuilder preview: () -> Preview,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.settings = settings
        self.footnote = footnote
        self.preview = preview()
        self.content = content()
    }

    var body: some View {
        Section {
            preview
            content
        } header: {
            if textSize.isAccessibilitySize {
                // The button's room would break the title's words.
                VStack(alignment: .leading, spacing: CrestSpacing.small) {
                    CrestSettingsSectionHeading(title: title)
                    if isModified { resetButton }
                }
            } else {
                HStack(spacing: CrestSpacing.small) {
                    CrestSettingsSectionHeading(title: title)
                    Spacer(minLength: CrestSpacing.small)
                    resetButton
                        .opacity(isModified ? 1 : 0)
                        .animation(
                            CrestMotion.surface.unlessReducingMotion(reduceMotion),
                            value: isModified
                        )
                        .disabled(!isModified)
                        .accessibilityHidden(!isModified)
                }
            }
        } footer: {
            if let footnote {
                CrestFormFootnote(footnote)
            }
        }
    }

    private var resetButton: some View {
        Button("Reset", action: settings.resetAll)
            .buttonStyle(.borderless)
            .controlSize(.small)
            .accessibilityLabel(Text("Reset \(Text(title)) to defaults"))
    }

    private var isModified: Bool { settings.isModified }
}

extension CrestSettingsGroup where Preview == EmptyView {
    init(
        _ title: LocalizedStringKey,
        settings: [CrestResettableSetting] = [],
        footnote: LocalizedStringKey? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title, settings: settings, footnote: footnote,
            preview: { EmptyView() }, content: content
        )
    }
}

#if DEBUG
    #Preview("Group reset") {
        @Previewable @State var opacity = 0.65
        Form {
            CrestSettingsGroup(
                "Appearance",
                settings: [CrestSettingValue($opacity, default: 1).resettable("Opacity")]
            ) {
                CrestSettingSlider("Opacity", value: CrestSettingValue($opacity, default: 1))
            }
        }.crestSettingsForm().frame(width: 420, height: 320)
    }
#endif
