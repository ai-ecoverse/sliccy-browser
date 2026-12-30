import Foundation
import Observation

/// The core's app-wide behavior preferences, as the settings bind them.
///
/// Once bound to the persistent store, every value reads the core's accepted
/// `AppPreferences` and every edit is an intent that sets the whole record,
/// filled from the read model; an edit the core refuses leaves the current
/// value in place. Before binding, and in previews and tests that never bind,
/// the store holds its own record.
@Observable
@MainActor
final class BrowserAppPreferenceStore {
    // MARK: - Static Variables

    static let shared = BrowserAppPreferenceStore()

    // MARK: - Variables

    private var browser: BrowserStore?
    /// The unbound record, and the bound fallback, the documented defaults,
    /// while the session has no record because the legacy import could not
    /// commit.
    private var detached: AppPreferences

    var preferences: AppPreferences {
        browser?.workspaceModel?.appPreferences ?? detached
    }

    var offersTranslation: Bool {
        get { preferences.offersTranslation }
        set { set { $0.offersTranslation = newValue } }
    }

    var automaticallyTranslates: Bool {
        get { preferences.automaticallyTranslates }
        set { set { $0.automaticallyTranslates = newValue } }
    }

    var checksSpelling: Bool {
        get { preferences.checksSpelling }
        set { set { $0.checksSpelling = newValue } }
    }

    /// Whether automatic Picture in Picture also floats a video playing
    /// without sound.
    var floatsMutedVideo: Bool { preferences.floatsMutedVideo }

    var redocksVideoOnFocus: Bool { preferences.redocksVideoOnFocus }

    /// Whether closing the Picture in Picture window pauses the video instead
    /// of leaving it playing in its tab.
    var pausesVideoOnPictureInPictureClose: Bool { preferences.pausesVideoOnPictureInPictureClose }

    var returnsToSavedURLOnFaviconClick: Bool { preferences.savedTabFaviconReturnsToSavedURL }

    /// Whether a saved tab stays as it is once its page is unloaded. Off,
    /// its row offers to delete it once it is unloaded.
    var unloadedSavedTabsStay: Bool { preferences.unloadedSavedTabsStay }

    var splitFocusFollowsMouse: Bool { preferences.splitFocusFollowsMouse }

    var automaticallyShowsDeveloperToolbar: Bool { preferences.automaticallyShowsDeveloperToolbar }

    /// Whether holding a Most Recent Tab shortcut shows the recent tabs, on
    /// the Mac; off, the shortcut jumps at once.
    var showsRecentTabs: Bool { preferences.showsRecentTabs }

    /// Whether quitting from the keyboard or the Quit menu item asks first.
    var confirmsQuit: Bool {
        get { preferences.confirmsQuit }
        set { set { $0.confirmsQuit = newValue } }
    }

    /// Whether the sidebar offers Tidy for open tabs. Off until the person
    /// turns it on.
    var offersTabTidying: Bool {
        get { preferences.offersTabTidying }
        set { set { $0.offersTabTidying = newValue } }
    }

    /// How the command palette ranks and arranges what it offers.
    var palette: PalettePreferences {
        get { preferences.palette }
        set { set { $0.palette = newValue } }
    }

    // MARK: - Initializers

    init(preferences: AppPreferences = .default) {
        detached = preferences
    }

    // MARK: - Actions - Binding

    /// Binds the projection to the persistent store and, the first time a
    /// session has no record, imports the values the settings stored before
    /// the core owned them. Later launches find the record and import nothing.
    func bind(to browser: BrowserStore, legacy: LegacyAppPreferences) {
        detached = .default
        self.browser = browser
        guard browser.workspaceModel?.appPreferences == nil else { return }
        browser.sendAppPreferences(ImportAppPreferences(workspaceID: browser.family.workspaceID, legacy: legacy))
    }

    // MARK: - Actions - Translation

    /// Records a source language's choice through the core's alias rules. An
    /// unbound store has no core to apply them and keeps its rules.
    func setTranslationRule(sourceID: String, targetID: String, isEnabled: Bool) {
        guard let browser else { return }
        browser.sendAppPreferences(
            SetTranslationRule(
                workspaceID: browser.family.workspaceID, sourceLanguage: sourceID, targetLanguage: targetID,
                isEnabled: isEnabled))
    }

    /// Whether pages in `translation`'s source language translate into its
    /// target by themselves, as Always Translate turns on.
    func alwaysTranslates(_ translation: BrowserPageTranslation) -> Bool {
        automaticallyTranslates && preferences.translationRules.decision(for: translation.sourceID)?.target != nil
    }

    /// Turns Always Translate on or off for `translation`'s source language,
    /// which turns automatic translation on too.
    func setAlwaysTranslates(_ enabled: Bool, _ translation: BrowserPageTranslation) {
        setTranslationRule(sourceID: translation.sourceID, targetID: translation.targetID, isEnabled: enabled)
        if enabled { automaticallyTranslates = true }
    }

    // MARK: - Actions - Commands

    /// Applies `edit` to the unbound value, or sends the record it makes of
    /// the current one to the core.
    private func set(_ edit: (inout AppPreferences) -> Void) {
        guard let browser else {
            edit(&detached)
            return
        }
        var next = preferences
        edit(&next)
        browser.sendAppPreferences(SetAppPreferences(workspaceID: browser.family.workspaceID, preferences: next))
    }
}
