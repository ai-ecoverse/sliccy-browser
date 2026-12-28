import SwiftUI

/// A row of a wide window's layout, across a bar or down a side: its buttons
/// in runs, each on one piece of glass where the row floats, and its fields,
/// strips and room in the width the core gives them.
struct MobileLayoutRow: View {
    // MARK: - Types

    /// Pieces that stand together: buttons side by side, or anything else on
    /// its own.
    private struct Run: Identifiable {
        var pieces: [LayoutPiece]

        var id: UUID { pieces[0].id }
        var holdsButtons: Bool { pieces[0].standsAsButton }
    }

    // MARK: - Static Variables

    static let height = MobileLayoutButtonLook.size.height

    // MARK: - Variables

    let id: UUID
    let pieces: [LayoutPiece]
    /// The pieces that found no room, which a More button at the end holds.
    var inMore: [LayoutPiece] = []
    let form: MobileLayoutPieceForm
    let spacing: CGFloat
    /// Whether the buttons float on glass of their own.
    let wearsGlass: Bool
    let context: MobileLayoutPieceContext

    @Environment(\.browserSidebarWidgetRuntime) private var widgets
    @Environment(\.mobileBrowserCommandContext) private var commands

    // MARK: - Actions - Drawing

    var body: some View {
        let runs = runs
        CrestGlassGroup {
            HStack(spacing: spacing) {
                BrowserLayoutRowFit(
                    row: LayoutRow(id: id, items: runs.map { .layoutPiece($0.pieces[0]) }), spacing: spacing,
                    folds: false, keptInView: [], core: context.browser.core
                ) {
                    ForEach(runs) { run in
                        view(of: run)
                            .layoutValue(key: BrowserLayoutRowFit.PieceID.self, value: run.id)
                            .layoutValue(key: BrowserLayoutRowFit.WholeWidth.self, value: wholeWidth(of: run.pieces[0]))
                    }
                }
                if !inMore.isEmpty {
                    MobileLayoutMoreButton(pieces: inMore, context: context)
                        .modifier(MobileLayoutRunGlass())
                }
            }
            .frame(height: Self.height)
            .environment(\.mobileLayoutRowFloats, wearsGlass)
        }
    }

    @ViewBuilder private func view(of run: Run) -> some View {
        let pieces = HStack(spacing: spacing) {
            ForEach(run.pieces) { piece in
                MobileLayoutPieceView(piece: piece, form: form, context: context)
                    .modifier(MobileLayoutPieceEditing(piece: piece, session: context.model.windowLayout.editing))
            }
        }
        .frame(height: Self.height)
        if run.holdsButtons {
            pieces.modifier(MobileLayoutRunGlass())
        } else {
            pieces
        }
    }

    // MARK: - Actions - Reading

    private var runs: [Run] {
        pieces.reduce(into: []) { runs, piece in
            guard !isEmpty(piece) else { return }
            if piece.standsAsButton, runs.last?.holdsButtons == true {
                runs[runs.count - 1].pieces.append(piece)
            } else {
                runs.append(Run(pieces: [piece]))
            }
        }
    }

    /// The width a piece that folds into a button needs to show whole, or zero
    /// for any other.
    private func wholeWidth(of piece: LayoutPiece) -> CGFloat {
        switch MobileLayoutPieceRole(piece) {
        case .spaces: MobileLayoutSpaces.fullWidth(in: context.browser)
        case .nowPlaying: MobileLayoutNowPlaying.fullWidth
        default: 0
        }
    }

    /// Whether the piece has nothing to show, so it takes no room either: no
    /// pinned tabs, no button of a group, or nothing that plays. The editor shows every piece.
    private func isEmpty(_ piece: LayoutPiece) -> Bool {
        guard !context.isArranging else { return false }
        if piece.isGroup { return context.shownButtons(of: piece, commands: commands).isEmpty }
        if piece.kind == .pinnedTabs { return context.shownSpace?.shownPins.isEmpty != false }
        guard piece.kind == .widgets else { return false }
        return MobileLayoutNowPlaying.instance(of: widgets, isPrivateBrowsing: context.browser.isPrivateBrowsing)
            == nil
    }
}
