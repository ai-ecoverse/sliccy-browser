import SwiftUI

/// How every Space's open tabs show on this device, as one small drawing for
/// each look. A sidebar beside the settings changes with the choice.
struct BrowserPlatformOpenTabsSettingsSection: View {
    // MARK: - Static Variables

    private static let columnSpacing: CGFloat = CrestSpacing.extraSmall
    /// How many drawings stand side by side at accessibility text sizes, where
    /// the names under them need the room.
    private static let accessibilityColumns = 2

    // MARK: - Variables

    /// The colors the drawings lie on.
    let paint: SpacePaint?

    private let appearance = BrowserDeviceAppearanceStore.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var nameSize: CGFloat = 13

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? Self.accessibilityColumns : OpenTabsLook.all.count
        return Array(repeating: GridItem(.flexible(), spacing: Self.columnSpacing, alignment: .top), count: count)
    }

    // MARK: - Initializers

    init(paint: SpacePaint?) {
        self.paint = paint
    }

    // MARK: - Body

    var body: some View {
        let standard = DeviceAppearance.default.openTabsLook
        let resettable = CrestResettableSetting(title: "Open Tabs", isDefault: appearance.openTabsLook == standard) {
            choose(standard)
        }
        CrestSettingsGroup("Open Tabs", settings: [resettable]) {
            LazyVGrid(columns: columns, spacing: CrestSpacing.large) {
                ForEach(OpenTabsLook.all, id: \.self, content: choice)
            }
            .padding(.vertical, CrestSpacing.small)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("open-tabs-look")
        }
    }

    private func choice(_ look: OpenTabsLook) -> some View {
        let isChosen = look == appearance.openTabsLook
        return VStack(spacing: CrestSpacing.small) {
            CrestSelectableCard(isSelected: isChosen, accessibilityLabel: Text(look.title), density: .miniature) {
                choose(look)
            } content: {
                MobileOpenTabsMiniature(look: look, paint: paint)
            }
            .accessibilityIdentifier("open-tabs-look-" + look.name)
            // The card already says the name.
            Text(look.title)
                .font(.system(size: nameSize, weight: isChosen ? .bold : .regular))
                .multilineTextAlignment(.center)
                .contentShape(.rect)
                .onTapGesture { choose(look) }
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions - Choice

    private func choose(_ look: OpenTabsLook) {
        withAnimation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion)) {
            appearance.send(ChooseOpenTabsLook(look: look))
        }
    }
}
