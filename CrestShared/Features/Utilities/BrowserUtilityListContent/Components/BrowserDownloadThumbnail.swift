import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// A download as its row or tile pictures it: the finished file's own
/// thumbnail as the system draws it, whole and in its own proportions within
/// its frame, or its icon where it has none; the file's kind and progress
/// while it arrives.
struct BrowserDownloadThumbnail: View {
    // MARK: - Types

    /// Where the picture stands: a row's icon or a tile's card.
    struct Style: Sendable {
        // MARK: - Static Variables

        /// A row's picture, a little larger than a tab's icon, so a photo or
        /// a page reads at a glance, and small enough to stand in the
        /// column the Library's other icons keep.
        static let row = Style(
            frame: CGSize(width: 28, height: 28), iconSize: 28, glyphSize: 17, cornerRadius: 4,
            keepsProportions: true)
        /// A tile's card, which the file lies on, a little in from its edge,
        /// its corners following the card's, one container inside its tile
        /// (``BrowserUtilityGridTileLabel``), where it reaches them.
        @MainActor static var tile: Style {
            let inset = BrowserSidebarMetrics.containerPadding
            return Style(
                frame: nil, iconSize: 44, glyphSize: 22,
                cornerRadius: max(BrowserSidebarMetrics.layerCornerRadius(depth: 1) - inset, 2),
                keepsProportions: true, inset: inset)
        }
        /// A file in the Library button's corner, piled up or in the
        /// button's list: whole and in its own proportions within its
        /// square, as a page or a photo lies on a desk.
        static let pile = Style(
            frame: CGSize(width: 40, height: 40), iconSize: 40, glyphSize: 22, cornerRadius: 4,
            keepsProportions: true)

        // MARK: - Variables

        /// The picture's size, or nil for the size its card gives it.
        let frame: CGSize?
        let iconSize: CGFloat
        let glyphSize: CGFloat
        /// The rounding of a thumbnail in a frame of its own, which edges
        /// it with a hairline; a card rounds and edges its own.
        let cornerRadius: CGFloat
        /// Whether a thumbnail keeps its own proportions within the frame
        /// rather than filling it, a text file's drawn as the page it would
        /// print on.
        var keepsProportions = false
        /// How far a thumbnail that keeps its proportions lies in from the
        /// edge of its frame.
        var inset: CGFloat = 0

        /// The size the system is asked to draw at.
        var requestSize: CGSize { frame ?? CGSize(width: 240, height: 168) }
    }

    /// A picture the system drew of the file, and whether it shows the
    /// file's contents or only its icon.
    private struct Picture {
        let image: CGImage
        let showsContents: Bool
    }

    /// A cached thumbnail paired with the file modification date it was drawn
    /// from so a file replaced in place refreshes asynchronously.
    private struct CachedEntry {
        let modified: Date?
        let picture: Picture
    }

    // MARK: - Static Variables

    /// The pictures already drawn, by destination path, size and scale, so a
    /// list shown again shows them at once without running synchronous
    /// `FileManager` queries during `body`.
    @MainActor private static var drawn: [String: CachedEntry] = [:]
    private static let drawnLimit = 200
    /// A page's width against its height, as a letter sheet's.
    private static let pageProportions: CGFloat = 8.5 / 11

    /// Clears the in-memory thumbnail cache under memory pressure; thumbnails
    /// regenerate lazily from disk when Downloads is viewed again.
    @MainActor static func clearCache() {
        drawn.removeAll()
    }

    // MARK: - Variables

    let row: DownloadRowPresentation
    let style: Style

    @Environment(\.displayScale) private var displayScale
    @State private var picture: Picture?

    private var download: DownloadState { row.download }

    var body: some View {
        content
            .frame(width: style.frame?.width, height: style.frame?.height)
            .frame(maxWidth: style.frame == nil ? .infinity : nil, maxHeight: style.frame == nil ? .infinity : nil)
            .task(id: destinationFileURL) {
                await draw()
            }
    }

    // MARK: - Actions - Drawing

    @ViewBuilder
    private var content: some View {
        let picture = picture ?? destinationFileURL.flatMap { Self.drawn[drawnKey(for: $0)]?.picture }
        if let picture, picture.showsContents, style.keepsProportions {
            let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
            Image(decorative: picture.image, scale: displayScale)
                .resizable()
                .scaledToFit()
                .clipShape(shape)
                .overlay { shape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline) }
                .padding(style.inset)
                .transition(.opacity)
        } else if let picture, picture.showsContents {
            let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
            Image(decorative: picture.image, scale: displayScale)
                .resizable()
                .scaledToFill()
                // No narrower than its frame's proposal, and no wider: a
                // wide picture is cut to the frame rather than widening it,
                // from its top, where a document's first lines stand.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipShape(shape)
                .overlay {
                    if style.frame != nil {
                        shape.strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline)
                    }
                }
                .transition(.opacity)
        } else if let picture {
            Image(decorative: picture.image, scale: displayScale)
                .resizable()
                .scaledToFit()
                .frame(width: style.iconSize, height: style.iconSize)
                .transition(.opacity)
        } else {
            BrowserDownloadStatusIcon(row: row)
                .font(.system(size: style.glyphSize, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: style.iconSize, height: style.iconSize)
        }
    }

    /// The finished file's destination URL, read without disk I/O in `body`.
    private var destinationFileURL: URL? {
        guard download.phase.isComplete,
            let destinationURL = download.destinationURL,
            destinationURL.isFileURL
        else { return nil }
        return destinationURL
    }

    private func drawnKey(for url: URL) -> String {
        let size = "\(style.requestSize.width)x\(style.requestSize.height)@\(displayScale)"
        return "\(url.path)|\(size)|\(style.keepsProportions)"
    }

    private func draw() async {
        guard let url = destinationFileURL else {
            picture = nil
            return
        }
        let path = url.path
        let fileInfo: (exists: Bool, modified: Date?) = await Task.detached(priority: .utility) {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
                return (false, nil)
            }
            return (true, attributes[.modificationDate] as? Date)
        }.value
        guard !Task.isCancelled else { return }
        let key = drawnKey(for: url)
        guard fileInfo.exists else {
            Self.drawn[key] = nil
            picture = nil
            return
        }
        if let cached = Self.drawn[key], cached.modified == fileInfo.modified {
            picture = cached.picture
            return
        }
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: style.requestSize, scale: displayScale, representationTypes: .all)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request),
            !Task.isCancelled
        else { return }
        let showsContents = representation.type == .thumbnail
        let image =
            showsContents && style.keepsProportions && Self.isText(url)
            ? Self.page(of: representation.cgImage) : representation.cgImage
        let drawn = Picture(image: image, showsContents: showsContents)
        if Self.drawn.count >= Self.drawnLimit { Self.drawn.removeAll() }
        Self.drawn[key] = CachedEntry(modified: fileInfo.modified, picture: drawn)
        withAnimation(CrestMotion.contentState) {
            picture = drawn
        }
    }

    // MARK: - Actions - Pages

    private static func isText(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.conforms(to: .text) == true
    }

    /// A text file's picture, which the system draws square, laid at the top
    /// of the page the text would print on. A picture already drawn as a page
    /// stays as it is.
    private static func page(of image: CGImage) -> CGImage {
        let height = Int((CGFloat(image.width) / pageProportions).rounded())
        guard image.height < height,
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: image.width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: height))
        context.draw(image, in: CGRect(x: 0, y: height - image.height, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }
}
