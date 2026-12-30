import SwiftUI

struct BrowserSpaceAccessView: View {
    let space: BrowserSpaceIdentity
    let accessController: BrowserSpaceAccessController
    let presentation: BrowserSpaceAccessPresentation
    /// The other Spaces a Peek or Quick Window may go to, or nil in a window,
    /// whose sidebar switches Spaces.
    let otherSpaces: BrowserTransientSpaceMenuRows?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        space: SpaceModel, accessController: BrowserSpaceAccessController,
        presentation: BrowserSpaceAccessPresentation = .standalone,
        otherSpaces: BrowserTransientSpaceMenuRows? = nil
    ) {
        self.space = BrowserSpaceIdentity(space: space)
        self.accessController = accessController
        self.presentation = presentation
        self.otherSpaces = otherSpaces
    }

    var body: some View {
        ScrollView {
            accessContent
                .frame(maxWidth: BrowserSpaceAccessLayout.maximumContentWidth)
                .padding(CrestSpacing.extraExtraLarge)
                .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.top, for: .initialOffset)
        .defaultScrollAnchor(
            dynamicTypeSize.isAccessibilitySize ? .top : .center,
            for: .alignment
        )
        .background {
            accessBackground
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("private-space-lock")
    }

    private var accessContent: some View {
        VStack(spacing: CrestSpacing.extraExtraLarge) {
            VStack(spacing: CrestSpacing.large) {
                BrowserSpaceSymbolArtwork(
                    identity: space,
                    size: BrowserSpaceAccessLayout.iconSize,
                    lockSize: 16
                )

                VStack(spacing: 6) {
                    Text(space.name)
                        .font(CrestTypography.display(BrowserSpaceAccessLayout.nameSize, relativeTo: .title))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)

                    Label("Space Locked", systemImage: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text("Unlock to view your tabs.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: CrestSpacing.medium) {
                Button {
                    Task { await accessController.unlock(space) }
                } label: {
                    BrowserSpaceAccessActionLabel(
                        isAuthenticating: accessController.isAuthenticating(space)
                    )
                }
                .buttonStyle(.crestPrimary)
                .frame(
                    maxWidth: dynamicTypeSize.isAccessibilitySize
                        ? .infinity : BrowserSpaceAccessLayout.maximumActionWidth
                )
                .disabled(accessController.authenticatingAssignment != nil)
                .accessibilityLabel(
                    accessController.isAuthenticating(space)
                        ? Text("Authenticating…") : Text("Unlock \(space.name)")
                )
                .accessibilityIdentifier("unlock-private-space")

                ZStack {
                    // Centered layouts reserve retry space. Accessibility layouts
                    // start at the top, so an error below cannot shift the button
                    // and empty message space need not lengthen the scroll.
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(BrowserSpaceAccessFailure.authenticationUnavailable.message)
                            .hidden()
                    }
                    if let failure = accessController.failure {
                        Text(failure.message)
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                if let otherSpaces, !otherSpaces.rows.isEmpty {
                    Menu {
                        otherSpaces
                    } label: {
                        Label("Switch Space", systemImage: "square.grid.2x2")
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.crestSecondary)
                    .accessibilityIdentifier("switch-private-space")
                }
            }
        }
    }

    @ViewBuilder
    private var accessBackground: some View {
        ZStack {
            if presentation == .contentOverlay, !reduceTransparency {
                CrestSurfaceLayer(shape: Rectangle())
            } else {
                Rectangle().fill(CrestBrandTheme.canvas)
            }
            BrowserSpaceBannerBackground(look: space.look)
                .opacity(
                    reduceTransparency
                        ? BrowserSpaceAccessLayout.opaqueBackgroundOpacity : BrowserSpaceAccessLayout.backgroundOpacity)
        }
        .ignoresSafeArea()
    }
}
