#if SLICCY
    import SwiftUI

    /// The rows of a tab's menu as the core answers them, with Send to Mac
    /// after the one that copies its link. A menu without that row, such as a
    /// folder's or a selection's, stays as it is.
    struct SliccyTabMenuRows<Rows: View>: View {
        // MARK: - Variables

        let rows: [MenuRow]
        let browser: BrowserStore
        /// Draws a run of the core's rows.
        @ViewBuilder let draw: ([MenuRow]) -> Rows

        /// Where the tab's link is copied, and the tab, unless its Space is the
        /// managed account's, which sends nothing.
        private var copying: (index: Int, tab: TabStateModel)? {
            for (index, row) in rows.enumerated() {
                guard case .menuActionRow(let action) = row, case .tabMenuChoice(let choice) = action.choice,
                    choice.action == .copyLinkURL, let space = browser.spaceModel(choice.spaceID), !space.isManaged,
                    let tab = space.shownTab(choice.tabID)
                else { continue }
                return (index, tab)
            }
            return nil
        }

        // MARK: - Actions - Drawing

        var body: some View {
            if let copying {
                draw(Array(rows[...copying.index]))
                SliccySendToMacMenu(browser: browser, tab: copying.tab)
                draw(Array(rows[(copying.index + 1)...]))
            } else {
                draw(rows)
            }
        }
    }
#endif
