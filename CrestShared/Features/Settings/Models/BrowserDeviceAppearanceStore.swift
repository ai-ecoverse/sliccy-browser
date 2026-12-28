import Foundation
import Observation
import SwiftUI

/// How Crest looks on this device, as the core keeps it: what every view
/// draws, choice by choice, and where a control sends the choice it makes.
///
/// Each group of choices is a model rather than a value, so a view tracks only
/// the choices it draws: a row that reads its border never re-renders while
/// someone drags the hover tint. A choice of no group reads straight from the
/// store, such as `sidebarOnRight`.
@MainActor @Observable @dynamicMemberLookup
final class BrowserDeviceAppearanceStore {
    // MARK: - Types

    struct PictureInPictureAppearance: Equatable {
        let borderWidth: CGFloat
        let cornerRadius: CGFloat

        var videoCornerRadius: CGFloat { max(0, cornerRadius - borderWidth) }
    }

    // MARK: - Static Variables

    static let shared = BrowserDeviceAppearanceStore()

    // MARK: - Variables

    /// How tabs look on every Space.
    let tabs = TabAppearanceModel(DeviceAppearance.default.tabs)
    /// How the address field looks on every Space.
    let address = AddressAppearanceModel(DeviceAppearance.default.address)
    let folders = FolderAppearanceModel(DeviceAppearance.default.folders)
    let groups = GroupAppearanceModel(DeviceAppearance.default.groups)
    /// The scheme the windows draw in now, as the platform reports it once
    /// the person's mode and the system's own appearance are applied.
    var shownColorScheme = ColorScheme.light
    /// Every choice of no group.
    private let appearance = DeviceAppearanceModel(.default)
    @ObservationIgnored private weak var core: CrestCore?

    /// Whether the windows dim Space colors now, as a dark scheme with some
    /// dimming does.
    var dimsSpaceColors: Bool { shownColorScheme == .dark && appearance.dimsSpaceColorsInDark }

    /// How the widget deck shows its widgets: as the person picked, or as
    /// their platform starts.
    var widgetLook: WidgetLook { appearance.widgetLook ?? DevicePlatform.current.standardWidgetLook }

    var pictureInPictureAppearance: PictureInPictureAppearance {
        PictureInPictureAppearance(
            borderWidth: appearance.showsPictureInPictureBorder ? CGFloat(appearance.windowBorderWidth) : 0,
            cornerRadius: appearance.usesSquarePictureInPictureCorners ? 0 : CrestRadius.control)
    }

    subscript<Value>(dynamicMember choice: KeyPath<DeviceAppearanceModel, Value>) -> Value {
        appearance[keyPath: choice]
    }

    // MARK: - Actions - Adoption

    /// Follows `core`'s appearance, once the core has carried what an older
    /// release kept in this launch's defaults.
    func adopt(
        into core: CrestCore, environment: BrowserLaunchEnvironment,
        standard: UserDefaults = ProductContainer.olderSettings
    ) {
        guard self.core !== core else { return }
        do {
            try core.send(
                AdoptDeviceAppearance(
                    legacy: BrowserLegacyDeviceDefaults.appearance(for: environment, standard: standard)))
        } catch {
            preconditionFailure("The core refused the device appearance: \(error)")
        }
        self.core = core
        if let layout = BrowserLegacyDeviceDefaults.takeLibraryLayout(for: environment, standard: standard) {
            send(ChooseLibraryLayout(layout: layout))
        }
        show(core.state.deviceAppearance)
        core.follow(DeviceAppearance.self, owner: self) { [weak self, weak core] appearance in
            guard let self, self.core === core else { return }
            show(appearance)
        }
    }

    private func show(_ appearance: DeviceAppearance) {
        self.appearance.update(appearance)
        tabs.update(appearance.tabs)
        address.update(appearance.address)
        folders.update(appearance.folders)
        groups.update(appearance.groups)
    }

    // MARK: - Actions - Choices

    /// Sends the core a choice, which shows here once the core has kept it.
    func send(_ choice: some DeviceAppearanceIntent) {
        _ = try? core?.send(choice)
    }

    /// A control's binding to the `value` of one choice, which sends what
    /// `choice` makes of the value it is set to.
    func binding<Value, Choice: DeviceAppearanceIntent>(
        _ value: @autoclosure @escaping @MainActor () -> Value, _ choice: @escaping @MainActor (Value) -> Choice
    ) -> Binding<Value> {
        Binding(get: { value() }, set: { self.send(choice($0)) })
    }
}
