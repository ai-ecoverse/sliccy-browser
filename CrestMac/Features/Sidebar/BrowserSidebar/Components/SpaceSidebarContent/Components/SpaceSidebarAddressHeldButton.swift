import SwiftUI

/// One button an address field holds, drawn for the page the field shows:
/// the site's own buttons act on that page, so they draw here; every other
/// command draws as its piece does in a bar, held in the field.
struct SpaceSidebarAddressHeldButton: View, BrowserLayoutCommandDrawing {
    // MARK: - Variables

    /// The button the layout puts in the field.
    let held: LayoutHeldButton
    /// The Site Controls of the page the field shows, while it shows a site.
    let siteControl: BrowserSiteControlConfiguration?
    /// The page the field shows.
    let page: BrowserPage?
    let pages: BrowserPagePool
    /// The layout whose pieces draw the buttons the field doesn't draw
    /// itself, or nil where it draws only its own.
    let pieces: BrowserLayoutPieceContext?

    // MARK: - Actions - Presentation

    var body: some View {
        held.command.drawn(by: self)
    }

    // MARK: - Actions - The Site's Own Buttons

    /// The page's Site Controls. A new page to ask for makes a new control,
    /// so the popover open for one page never shows another's. On the page of
    /// a Space beside the shown one they only draw, as nothing asks from
    /// there.
    @ViewBuilder func siteControls(_ command: BrowserCommand) -> some View {
        if let siteControl, pieces?.isBeside == true {
            BrowserSiteControlTrigger(
                isPresented: .constant(false), blockedPopupNotice: siteControl.page.blockedPopupNotice)
        } else if let siteControl {
            BrowserSiteControlButton(configuration: siteControl)
                .id(ObjectIdentifier(siteControl.page))
                .waitingPromptHosts(of: pages)
        }
    }

    /// Copy Page Link copies the link of the page the field shows.
    @ViewBuilder func plain(_ command: BrowserCommand) -> some View {
        if command != .copyPageLink {
            asPiece
        } else if let page {
            BrowserAddressCopyURLButton(page: page)
        }
    }

    // MARK: - Actions - Commands as Their Pieces Draw Them

    func historyStep(_ command: BrowserCommand) -> some View { asPiece }
    func reload(_ command: BrowserCommand) -> some View { asPiece }
    func library(_ command: BrowserCommand) -> some View { asPiece }
    func downloads(_ command: BrowserCommand) -> some View { asPiece }
    func extensions(_ command: BrowserCommand) -> some View { asPiece }

    /// The command's piece, one cell, held in the field.
    @ViewBuilder private var asPiece: some View {
        if let pieces {
            BrowserLayoutPieceView(
                piece: held.part.unsized(id: held.id, cellID: held.id, hides: held.hides).sized(units: 1), form: .held,
                context: pieces)
        }
    }
}
