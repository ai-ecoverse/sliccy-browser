import SwiftUI

/// The Library button in the Space switcher's corner at the window's edge:
/// opens the shown Space's Library in the sidebar, or closes it.
///
/// It bounces as a download lands in it, and its badge rings with running
/// downloads' progress (``BrowserSidebarLibraryCornerLayer``). Its menu opens
/// one of the Library's lists on its own.
///
/// Finished files nobody has looked at pile up in place of its icon, the
/// newest on top, drawn above it with the badge that counts new downloads
/// (``BrowserSidebarLibraryCornerLayer``). The top one is the file itself:
/// clicking it opens it, and dragging it picks it up and hands it to a
/// folder, the page or another app (``BrowserDownloadFilePickUp``).
/// Either takes it off the pile, and opening the Library clears the pile, as
/// the person has seen the files there. Resting the pointer on the button
/// lists the newest downloads out of it, toward the window's free room
/// (``BrowserSidebarLibraryFlyout``).
struct BrowserSidebarLibraryButton: View {
    // MARK: - Variables

    let isOpen: Bool
    let newDownloads: [DownloadState]
    /// The finished files nobody has looked at, newest first.
    let stacked: [DownloadRowPresentation]
    /// Whether the button has downloads to list when the pointer rests on it.
    let listsDownloads: Bool
    let toggle: () -> Void
    /// Opens the Library on one of its lists.
    let open: (BrowserUtilitySurface) -> Void
    /// What the hand does with the pile's top file.
    let topHand: BrowserDownloadFilePickUp.Hand
    /// Reports where the button lies, so a finished download flies to it.
    let recordFrame: (CGRect) -> Void
    let flyout: BrowserSidebarLibraryFlyoutPresentation
    /// The Library's view the button opens: the whole Library, or its
    /// downloads, as a layout's Downloads button does.
    var surface = BrowserUtilitySurface.library
    /// Whether new files pile on this button and its pointer lists them,
    /// rather than on another the layout places.
    var carriesDownloads = true
    /// How the button stands, which its list of downloads leaves it by.
    var form = BrowserLayoutPieceForm.row
    /// What the button runs in the window, which its tooltip names with its
    /// keys, or nil for the button's own name alone.
    var action: BrowserLayoutCommandAction?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The layout editor's picture of the button lists nothing.
    @Environment(\.browserLayoutIsPicture) private var isPicture
    @Environment(BrowserMacDownloadFeedbackState.self) private var downloadFeedback: BrowserMacDownloadFeedbackState?

    // MARK: - Initializers

    init(
        isOpen: Bool, newDownloads: [DownloadState], stacked: [DownloadRowPresentation], listsDownloads: Bool,
        toggle: @escaping () -> Void,
        open: @escaping (BrowserUtilitySurface) -> Void, topHand: BrowserDownloadFilePickUp.Hand,
        recordFrame: @escaping (CGRect) -> Void, flyout: BrowserSidebarLibraryFlyoutPresentation
    ) {
        self.isOpen = isOpen
        self.newDownloads = newDownloads
        self.stacked = stacked
        self.listsDownloads = listsDownloads
        self.toggle = toggle
        self.open = open
        self.topHand = topHand
        self.recordFrame = recordFrame
        self.flyout = flyout
    }

    /// The Library button of the window `context` stands for, for its shown
    /// Space, or its Downloads button where `surface` is the downloads. A
    /// locked Space's files stay hidden behind the plain icon, and a button
    /// that doesn't `carriesDownloads` shows none. Its list of downloads
    /// leaves it as the button stands in `form`.
    init(
        context: BrowserSidebarContext, flyout: BrowserSidebarLibraryFlyoutPresentation,
        surface: BrowserUtilitySurface = .library, carriesDownloads: Bool = true,
        form: BrowserLayoutPieceForm = .row, action: BrowserLayoutCommandAction? = nil
    ) {
        let space = context.browser.shownSpace
        let downloadCenter = context.pageAccess.downloadCenter
        let corner = BrowserSidebarLibraryCorner(context: context)
        let utility = context.utilityPresentation
        let stacked = carriesDownloads ? corner.stacked : []
        self.init(
            isOpen: surface == .library ? utility.surface != nil : utility.surface == surface,
            newDownloads: carriesDownloads
                ? space.map { downloadCenter.unacknowledgedItems(for: $0.profileID) } ?? [] : [],
            stacked: stacked,
            listsDownloads: carriesDownloads && !corner.listed.isEmpty,
            toggle: surface == .library
                ? utility.toggleLibrary
                : { utility.surface == surface ? utility.dismiss(surface) : utility.present(surface) },
            open: utility.present,
            topHand: stacked.first.map { corner.hand(for: $0.download, presentation: flyout) }
                ?? BrowserDownloadFilePickUp.Hand(),
            recordFrame: carriesDownloads ? utility.recordTriggerFrame : { _ in },
            flyout: flyout
        )
        self.surface = surface
        self.carriesDownloads = carriesDownloads
        self.form = form
        self.action = action
    }

    // MARK: - Actions - Drawing

    var body: some View {
        face
            .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: stacked.isEmpty)
            .contextMenu {
                Group {
                    ForEach(BrowserUtilitySurface.all) { surface in
                        Button(String(localized: surface.title), systemImage: surface.systemImage) {
                            open(surface)
                        }
                    }
                }
                .crestMenuActionLabelStyle()
            }
            .accessibilityValue(accessibilityValue)
            .accessibilityIdentifier("library-button")
            .onHover { hovering in
                guard carriesDownloads else { return }
                flyout.pointerOnButton(hovering && !isPicture, hasDownloads: listsDownloads)
            }
            .anchorPreference(key: BrowserSidebarLibraryFlyout.CornerAnchor.self, value: .bounds) {
                carriesDownloads ? BrowserSidebarLibraryFlyout.Corner(bounds: $0, form: form) : nil
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                // A finished download flies to the real button, never to a
                // picture of it.
                if !isPicture { recordFrame(frame) }
            }
    }

    /// The place of the pile of new files, whose top one the hand opens or
    /// picks up there, or the Library's own icon. The pile itself lies above
    /// the button, so it can rise into the list.
    @ViewBuilder
    private var face: some View {
        if let top = stacked.first, let fileURL = top.download.finishedFileURL {
            Button(action: topHand.open) {
                // Holds the button's size, which the icon gives it.
                Image(systemName: symbol)
                    .hidden()
            }
            .overlay {
                GeometryReader { proxy in
                    let size = BrowserSidebarLibraryStack.pileSize
                    BrowserDownloadFilePickUp(
                        fileURL: fileURL,
                        picture: BrowserDownloadThumbnail(row: top, style: .pile),
                        pictureFrame: CGRect(
                            x: (proxy.size.width - size) / 2, y: (proxy.size.height - size) / 2, width: size,
                            height: size),
                        hand: topHand)
                }
            }
            .help(Text(verbatim: top.download.filename))
            .accessibilityLabel(Text("Open \(top.download.filename)"))
        } else {
            Button(String(localized: surface.title), systemImage: symbol, action: toggle)
                .symbolVariant(isOpen ? .fill : .none)
                .symbolEffect(.bounce, value: reduceMotion || !carriesDownloads ? nil : downloadFeedback?.arrivalCount)
                .commandHelp(action?.command, titled: action?.title ?? String(localized: surface.title))
                .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
        }
    }

    /// The button's icon: the Library's books, or its view's own.
    private var symbol: String {
        surface == .library ? "books.vertical" : surface.systemImage
    }

    private var accessibilityValue: String {
        let state = isOpen ? String(localized: "Open") : String(localized: "Closed")
        guard !newDownloads.isEmpty else { return state }
        return String(localized: "\(state), \(newDownloads.count) new downloads")
    }
}
