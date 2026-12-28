import Foundation
import XCTest

@testable import Crest

@MainActor
final class BrowserSpaceBrandingTests: XCTestCase {
    private typealias Key = BrowserLegacyDeviceDefaults.AppearanceKey

    private let environment = BrowserLaunchEnvironment(values: [:], isXCTestRuntime: false)

    func testAppearanceAdoptionCarriesTheOldDefaultsAndKeepsThemForRollback() throws {
        let name = "crest-test-appearance-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        defaults.set(0.0, forKey: Key.windowBorderWidth.rawValue)
        defaults.set(240.0, forKey: Key.sidebarSlideDuration.rawValue)
        defaults.set(1.15, forKey: Key.tabScale.rawValue)
        defaults.set(true, forKey: Key.revealsSidebarOnSpaceShortcut.rawValue)
        defaults.set(false, forKey: Key.animatesSpacePages.rawValue)
        defaults.set(false, forKey: Key.foldersShowTabCounts.rawValue)
        let store = BrowserDeviceAppearanceStore()
        let core = try CrestCore(configuration: AppConfiguration(storageDirectory: directory.path))

        store.adopt(into: core, environment: environment, standard: defaults)
        XCTAssertTrue(store.isBorderless)
        XCTAssertEqual(store.sidebarSlideLength, 160)
        XCTAssertEqual(store.tabSize, 1.2)
        XCTAssertTrue(store.revealsSidebarOnSpaceShortcut)
        XCTAssertFalse(store.animatesSpacePages)
        XCTAssertFalse(store.folders.showsTabCounts)

        store.send(SetAppearanceNumber(number: .windowBorderWidth, value: 6))
        XCTAssertEqual(store.windowBorderWidth, 6)
        XCTAssertEqual(defaults.double(forKey: Key.windowBorderWidth.rawValue), 0)
        XCTAssertEqual(defaults.double(forKey: Key.sidebarSlideDuration.rawValue), 240)
    }

    func testTabChoicesSavedBeforeTheSelectedTabStyleKeepTheirOwnAndTakeTheStandardStyle() throws {
        let name = "crest-test-appearance-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let saved = """
            {"borders":"selected","outlinesSelectedTabs":true,"usesWebsitePinColor":false,"dimsUnloadedTabs":true,
            "pinFill":0,"pinGlow":0,"hoverFill":0,"statusStyle":"badge","showsAudioVisualizer":true}
            """
        defaults.set(Data(saved.utf8), forKey: Key.tabs.rawValue)

        let tabs = try XCTUnwrap(BrowserLegacyDeviceDefaults.appearance(for: environment, standard: defaults)).tabs
        XCTAssertTrue(tabs.outlinesSelectedTabs)
        XCTAssertFalse(tabs.usesWebsitePinColor)
        XCTAssertEqual(tabs.selectedTabStyle, DeviceAppearance.default.tabs.selectedTabStyle)
        XCTAssertEqual(tabs.selectedTabOpacity, DeviceAppearance.default.tabs.selectedTabOpacity)
        XCTAssertTrue(tabs.tintsSelectedPins)
    }
}
