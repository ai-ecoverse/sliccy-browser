import Foundation
import SwiftUI

struct BrowserDownloadFinishedAction: View {
    let action: DownloadRowAction
    let destinations: [DownloadDestination]
    let open: (DownloadDestination) -> Void

    var body: some View {
        if !destinations.isEmpty {
            ZStack {
                Image(systemName: action.symbol)
                    .accessibilityHidden(true)

                Menu {
                    ForEach(destinations, id: \.self) { destination in
                        Button(destination.title, systemImage: destination.symbol) {
                            open(destination)
                        }
                    }
                    .crestMenuActionLabelStyle()
                } label: {
                    Color.clear
                        .frame(
                            width: BrowserUtilitySwitcherLayout.buttonSize,
                            height: BrowserUtilitySwitcherLayout.buttonSize
                        )
                        .contentShape(.rect)
                }
                .labelStyle(.titleAndIcon)
                .menuIndicator(.hidden)
                .modifier(BrowserPlatformUtilityFilterMenuStyle())
                .frame(
                    width: BrowserUtilitySwitcherLayout.buttonSize,
                    height: BrowserUtilitySwitcherLayout.buttonSize
                )
                .clipped()
                .accessibilityLabel(Text(action.title))
            }
            .frame(
                width: BrowserUtilitySwitcherLayout.buttonSize,
                height: BrowserUtilitySwitcherLayout.buttonSize
            )
            .help(Text(action.title))
        }
    }
}
