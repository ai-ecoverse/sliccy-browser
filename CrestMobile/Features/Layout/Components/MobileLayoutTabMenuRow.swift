import SwiftUI

/// A tab as a row of a menu, which shows its page. A menu draws its rows as
/// symbols and text, so the tab wears its symbol rather than its site's icon.
struct MobileLayoutTabMenuRow: View {
    // MARK: - Variables

    let tab: TabStateModel
    let list: BrowserSidebarListContext
    let context: MobileLayoutPieceContext

    var body: some View {
        let icon = BrowserTabFaviconSubject(tab: tab, image: nil)
        Button {
            context.selectTab(tab.id)
        } label: {
            Label {
                Text(verbatim: tab.shownTitle)
            } icon: {
                Image(systemName: icon.nativeContent == nil ? TabIconMode.webSymbol : icon.symbol)
            }
        }
        .crestMenuActionLabelStyle()
    }
}
