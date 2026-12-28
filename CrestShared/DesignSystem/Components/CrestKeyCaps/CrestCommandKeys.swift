import SwiftUI

/// The keys the person runs `command` by now, at the end of a row that runs
/// it. It shows nothing for a row without a command, for a command without
/// keys, or where its keys act elsewhere.
struct CrestCommandKeys: View {
    // MARK: - Variables

    let command: BrowserCommand?

    @Environment(\.browserShortcuts) private var shortcuts
    @Environment(\.commandKeysActHere) private var keysActHere

    // MARK: - Actions - Drawing

    var body: some View {
        CrestKeyCaps(caps: keysActHere ? command.flatMap { shortcuts?.keyCaps(for: $0) } ?? [] : [])
    }
}
