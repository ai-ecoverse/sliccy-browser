import SwiftUI
import UIKit

/// Has the line of cards this goes on keep every sideways drag that starts on
/// it, at its first and last card too, where it would otherwise hand the drag
/// to the Space pager around it.
struct BrowserPlatformLineScrollModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            MobileLineScrollAnchor()
                .accessibilityHidden(true)
        }
    }
}

private struct MobileLineScrollAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> MobileLineScrollAnchorView {
        MobileLineScrollAnchorView()
    }

    func updateUIView(_ view: MobileLineScrollAnchorView, context: Context) {}
}

/// Draws nothing and takes no touches; it finds the scroll view of its line.
final class MobileLineScrollAnchorView: UIView {
    // MARK: - Static Variables

    /// The scroll views that hold a line of cards.
    static let lines = NSHashTable<UIScrollView>.weakObjects()

    // MARK: - Initializers

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    // MARK: - Actions - Hosting

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let line = enclosingScrollViews.first else { return }
        line.transfersHorizontalScrollingToParent = false
        Self.lines.add(line)
    }
}

extension UIView {
    /// The scroll views around the view, from the nearest one outward.
    var enclosingScrollViews: [UIScrollView] {
        sequence(first: self, next: \.superview).dropFirst().compactMap { $0 as? UIScrollView }
    }
}
