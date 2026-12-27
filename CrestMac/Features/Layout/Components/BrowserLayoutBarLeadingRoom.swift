import Combine
import SwiftUI

/// The room over the side at a bar's leading end that the bar leaves free:
/// as far in as the window's stage has the page now, or the top bar's own
/// pieces past the corner's, frame by frame as it moves the page.
struct BrowserLayoutBarLeadingRoom: View {
    // MARK: - Variables

    /// The room where no stage moves the page.
    let standing: CGFloat
    /// Whether the bar's own pieces stand past pieces the window's corner
    /// holds at its start.
    let pastLead: Bool

    @Environment(\.browserShellStageBarRoom) private var room
    /// The room to the page and to the top bar's own pieces as the stage
    /// last moved them.
    @State private var moved: (page: CGFloat, top: CGFloat)?

    // MARK: - Actions - Presentation

    var body: some View {
        Color.clear
            .frame(width: (moved ?? room.map { ($0.page, $0.top) }).map { pastLead ? $0.top : $0.page } ?? standing)
            .allowsHitTesting(false)
            .onReceive(room?.changes.eraseToAnyPublisher() ?? Empty().eraseToAnyPublisher()) { _ in
                moved = room.map { ($0.page, $0.top) }
            }
    }
}
