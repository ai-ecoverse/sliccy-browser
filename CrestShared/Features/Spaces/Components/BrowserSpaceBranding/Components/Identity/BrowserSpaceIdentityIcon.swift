import SwiftUI

struct BrowserSpaceIdentityIcon: View {
    let identity: BrowserSpaceIdentity
    var size: CGFloat = 24
    /// Whether a plain symbol takes the color of the text beside it, as it
    /// must on the Space's own color, rather than the Space's accent.
    var takesTextColor = false

    private var symbolStyle: AnyShapeStyle {
        takesTextColor ? AnyShapeStyle(.primary) : identity.paint.fill(of: .accent).style
    }

    init(space: some BrowserSpaceIdentifying, size: CGFloat = 24) {
        self.init(identity: space.identity, size: size)
    }

    init(identity: BrowserSpaceIdentity, size: CGFloat = 24, takesTextColor: Bool = false) {
        self.identity = identity
        self.size = size
        self.takesTextColor = takesTextColor
    }

    var body: some View {
        Group {
            switch BrowserSpaceIdentityArtwork(identity) {
            case .crest:
                BrowserSpaceCrestIcon(look: identity.look, size: size)
            case .symbol(let systemImage):
                if let emoji = BrowserIconSymbol.emoji(from: systemImage) {
                    Text(emoji)
                        .font(.system(size: size * 0.68))
                        .frame(width: size, height: size)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: size * 0.56, weight: .semibold))
                        .foregroundStyle(symbolStyle)
                        .frame(width: size, height: size)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
    #Preview("Symbol and locked crest") {
        HStack(spacing: 24) {
            BrowserSpaceIdentityIcon(space: BrowserSpaceBrandingPreviewFixture.simpleSpace, size: 32)
            BrowserSpaceIdentityIcon(space: BrowserSpaceBrandingPreviewFixture.crestSpace, size: 64)
        }.padding()
    }
#endif
