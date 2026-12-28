import Foundation
import Observation

/// Whether the Library button's list of recent downloads shows above it, and
/// what the hand is doing with the files in its corner.
///
/// The list shows once the pointer has rested on the button as long as it
/// rests on a tab before the tab's preview shows, and goes a moment after the
/// pointer leaves both the button and the list, so the pointer can move from
/// one to the other. Opening the Library or a file, or handing a file on,
/// hides it at once; it stays while a file is carried out of it.
@MainActor
@Observable
final class BrowserSidebarLibraryFlyoutPresentation {
    // MARK: - Variables

    /// Whether the list shows.
    private(set) var isShown = false
    /// Whether the pointer rests on the button.
    private(set) var isOnButton = false
    /// The file under the pressed button.
    private(set) var pressedID: UUID?
    /// The file last picked up from the corner, whose picture travels with
    /// the pointer, so its own place shows empty until it is put back. A file
    /// handed on keeps its place empty as it leaves.
    private(set) var carriedID: UUID?
    /// Whether a file picked up from the corner is still in the hand.
    private var isCarrying = false

    @ObservationIgnored private var isOnList = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// Whether the person is using what comes out of the button: its list
    /// shows, or a file from it is in the hand.
    var isInUse: Bool { isShown || isCarrying }

    // MARK: - Mutators

    /// The pointer came onto the button or left it. The list shows only where
    /// it has something to list.
    func pointerOnButton(_ isOn: Bool, hasDownloads: Bool) {
        isOnButton = isOn
        if isOn, hasDownloads, !isShown, pressedID == nil, !isCarrying {
            wait(BrowserTabPreviewState.restDelay) { $0.show() }
        } else {
            settle()
        }
    }

    /// The pointer came onto the list or left it.
    func pointerOnList(_ isOn: Bool) {
        isOnList = isOn
        settle()
    }

    /// The button went down on a file or came up. A press holds the list back
    /// rather than opening it under the hand.
    func press(_ fileID: UUID, isDown: Bool) {
        if isDown {
            pressedID = fileID
            if !isShown { cancelPending() }
        } else if pressedID == fileID {
            pressedID = nil
        }
    }

    /// The file was picked up and travels with the pointer.
    func lift(_ fileID: UUID) {
        pressedID = nil
        isCarrying = true
        carriedID = fileID
        if !isShown { cancelPending() }
    }

    /// The carried file was put down: handed on, which hides the list, or back
    /// in its place, which shows it again.
    func put(_ fileID: UUID, isHandedOn: Bool) {
        isCarrying = false
        if isHandedOn {
            dismiss()
        } else {
            if carriedID == fileID { carriedID = nil }
            settle()
        }
    }

    /// Hides the list at once, as the person acts on it.
    func dismiss() {
        cancelPending()
        isShown = false
    }

    private func show() {
        isShown = true
        if !isCarrying { carriedID = nil }
    }

    /// Keeps the list while the pointer is on the button or the list, or a
    /// file is carried out of it, and hides it a moment after the pointer
    /// leaves both.
    private func settle() {
        guard !isOnButton, !isOnList, !isCarrying else {
            if isShown { cancelPending() }
            return
        }
        guard isShown else {
            cancelPending()
            return
        }
        wait(BrowserTabPreviewState.leaveDelay) { $0.isShown = false }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    private func wait(
        _ delay: Duration, then change: @escaping @MainActor (BrowserSidebarLibraryFlyoutPresentation) -> Void
    ) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            change(self)
            self.pending = nil
        }
    }
}
