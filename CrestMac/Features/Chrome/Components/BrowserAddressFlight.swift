import AppKit
import SwiftUI

/// Text painted only while the editor is entering or leaving. A shared
/// domain stays opaque while the scheme and the selection appear around it.
struct BrowserAddressFlight: ViewModifier, Animatable {
    // MARK: - Variables

    nonisolated var progress: CGFloat
    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    let frame: CGRect
    let prefix: String
    let host: String
    let suffix: String
    let distance: CGFloat
    let matches: Bool
    let moving: Bool
    let stacked: Bool

    // MARK: - Initializers

    init(text: String?, domain: String, frame: CGRect, original: String, stacked: Bool, progress: CGFloat) {
        self.progress = progress
        self.frame = frame
        self.stacked = stacked
        moving = text != nil
        guard let text else {
            prefix = ""
            suffix = ""
            host = ""
            distance = 0
            matches = false
            return
        }
        if stacked {
            prefix = ""
            host = ""
            suffix = text
            distance = -frame.minX
            matches = false
            return
        }
        let font = NSFont.preferredFont(forTextStyle: .body)
        let components = URLComponents(string: text)
        let range = components?.string == text ? components?.rangeOfHost : nil
        var start = range?.lowerBound ?? text.startIndex
        if let range, text[range].lowercased().hasPrefix("www.") {
            start = text.index(start, offsetBy: 4)
        }
        prefix = String(text[..<start])
        let remainder = text[start...]
        let expected = NSFont.preferredFont(forTextStyle: .callout)
        let width = (domain as NSString).size(withAttributes: [.font: expected]).width
        matches = text == original && range != nil && remainder.hasPrefix(domain) && frame.width >= width.rounded(.down)
        host = matches ? domain : ""
        suffix = String(remainder.dropFirst(host.count))
        let inset = (prefix as NSString).size(withAttributes: [.font: font]).width
        distance = inset - frame.minX
    }

    // MARK: - Actions - Presentation

    /// This modifier stays mounted before and after the move so SwiftUI has
    /// both ends of the interpolation even on the first frame of a new edit.
    func body(content: Content) -> some View {
        let x = distance * progress
        let p = progress
        let center = frame.midY
        let verticalProgress = stacked ? 0 : p
        content
            .opacity(1 - progress)
            .visualEffect { effect, proxy in
                effect.offset(x: x, y: (proxy.size.height / 2 - center) * verticalProgress)
            }
            .overlay {
                if moving {
                    GeometryReader { proxy in
                        label(height: proxy.size.height)
                            .frame(height: proxy.size.height)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }

    private func label(height: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text(verbatim: prefix).opacity(progress)
            Text(verbatim: host)
            Text(verbatim: suffix).opacity(progress)
        }
        .font(.body)
        .lineLimit(1)
        .fixedSize()
        .background { Color(nsColor: .selectedTextBackgroundColor).opacity(progress) }
        .offset(
            x: -distance * (1 - progress),
            y: stacked ? 0 : (frame.midY - height / 2) * (1 - progress))
    }
}
