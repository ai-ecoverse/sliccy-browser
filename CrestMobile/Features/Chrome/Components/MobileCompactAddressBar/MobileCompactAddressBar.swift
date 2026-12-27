import SwiftUI

/// The address in a phone's bar: the site and the two controls the bar's
/// layout stands at its ends. Out of the way it shrinks into a capsule with
/// only the site's name, which a tap grows back.
struct MobileCompactAddressBar: View {
    // MARK: - Static Variables

    /// The bar keeps its height, as a system toolbar does, so the address
    /// grows only as far as fits.
    private static let largestText = DynamicTypeSize.xxLarge

    // MARK: - Variables

    let browser: BrowserStore
    @Binding var text: String
    @Binding var isEditing: Bool
    let isSecure: Bool
    let progress: Double
    let isLoading: Bool
    let pageActions: MobileSelectedPageActionPort?
    /// What stands at the address's ends and what that acts on, or nil where
    /// the address stands alone.
    let context: MobileBarContext?
    /// Whether the address has shrunk to the site's name.
    var isShrunk = false
    /// Grows the address back.
    var showToolbar: () -> Void = {}
    let transition: MobileCompactChromeTransition
    let transitionEnded: (CGSize) -> Void
    let beginNewTab: () -> Void
    let submit: () -> Void
    /// Moves to the tab before or after the shown one, which VoiceOver offers
    /// as actions on the address. Nil where the bar walks no tabs.
    var stepTab: ((AdjacentDirection) -> Void)?
    /// Opens the command palette over the bar, which a tap on the address
    /// does; without it the address edits in place.
    var openPalette: (() -> Void)?
    /// Whether the palette grown out of the bar shows, its input line in the
    /// bar's place.
    var isPaletteShown = false
    /// The namespace in which the palette grows out of the bar.
    var commandSurfaceNamespace: Namespace.ID?
    var commandPaletteHandoff = BrowserCommandPaletteHandoff.neither

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        // One capsule in both forms, so its glass shrinks and grows rather
        // than one giving way to another.
        ZStack {
            contents
                .padding(.horizontal, MobileCompactAddressBarLayout.horizontalPadding)
                .frame(maxWidth: .infinity, minHeight: MobileCompactAddressBarLayout.minimumHeight)
                .frame(width: isShrunk ? 0 : nil, height: isShrunk ? MobileBrowserChromeLayout.capsuleHeight : nil)
                .animation(shrinkingFade) { $0.opacity(isShrunk ? 0 : 1) }
                .allowsHitTesting(!isShrunk)
                .accessibilityHidden(isShrunk)
            Text(shrunkName)
                .font(.footnote.weight(.semibold))
                .dynamicTypeSize(...Self.largestText)
                .lineLimit(1)
                .padding(.horizontal, MobileCompactAddressBarLayout.horizontalPadding)
                .frame(minHeight: MobileBrowserChromeLayout.capsuleHeight)
                .animation(shrinkingFade) { $0.opacity(isShrunk ? 1 : 0) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(.capsule)
        .background {
            fieldShape
                .fill(.tint.opacity(isLoading ? BrowserSidebarAddressFieldMetrics.loadingFillOpacity : 0))
                .scaleEffect(x: loadingProgress, anchor: .leading)
                .mask(fieldShape)
                .animation(
                    CrestMotion.loadingProgress.unlessReducingMotion(reduceMotion),
                    value: loadingProgress
                )
        }
        // The palette grown out of the bar takes its place. The bar's glass
        // container draws the glass, so the glass itself steps aside rather
        // than fading with the bar's contents.
        .animation(commandPaletteHandoff.fieldAnimation.unlessReducingMotion(reduceMotion)) {
            $0.opacity(isPaletteShown ? 0 : 1)
        }
        .glassEffect(isPaletteShown || isCarried ? .identity : .regular.interactive(), in: fieldShape)
        .anchorPreference(key: MobileCompactCommandPaletteLayer.FieldAnchor.self, value: .bounds) { $0 }
        .background { commandPaletteAnchor }
        .overlay { if isShrunk { growButton } }
        .allowsHitTesting(!isPaletteShown)
        .accessibilityHidden(isPaletteShown)
        // The address always stands here, so what a site asks waits for the
        // person whether or not Site Controls have a button of their own.
        .pagePermissionHost(pageActions?.activePage?.sitePermissionRequests)
        .modifier(
            MobileCompactChromeTransitionModifier(
                transition: transition,
                transitionEnded: transitionEnded
            )
        )
    }

    // MARK: - Actions - Measuring

    /// How large the address draws at `textSize`, beside the standard size.
    static func textScale(at textSize: DynamicTypeSize) -> Double {
        let traits = UITraitCollection(
            preferredContentSizeCategory: UIContentSizeCategory(min(textSize, largestText)))
        return Double(UIFontMetrics(forTextStyle: .callout).scaledValue(for: 100, compatibleWith: traits)) / 100
    }

    // MARK: - Actions - Drawing the address

    private var contents: some View {
        HStack(spacing: MobileCompactAddressBarLayout.itemSpacing) {
            leadingEnd

            BrowserAddressContent(
                text: $text,
                isEditing: $isEditing,
                displayAddress: displayAddress,
                activate: openPalette,
                longPressAction: beginNewTab,
                display: BrowserDeviceAppearanceStore.shared.address.display,
                submit: submit
            )
            .dynamicTypeSize(...Self.largestText)
            .modifier(
                MobileTabStepActions(
                    step: isEditing ? nil : stepTab, showTabs: isEditing ? nil : context?.showTabsFromAddress)
            )
            .modifier(MobileBarPieceVoice(piece: .address, bar: context?.bar))

            if !isEditing, let page = pageActions?.activePage, page.credentialHeldSaveCandidate != nil {
                // The password the person answered Not Now to, still theirs
                // to save while the page stays on its site.
                Button("Save Password", systemImage: "key.fill", action: page.reofferCredentialSaveCandidate)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .frame(
                        width: MobileCompactAddressBarLayout.clearControlSize.width,
                        height: MobileCompactAddressBarLayout.clearControlSize.height
                    )
                    .transition(.opacity.combined(with: .scale(scale: CrestMotion.entranceScale)))
                    .accessibilityHidden(isArranged)
                    .accessibilityIdentifier("browser-address-save-password")
            }

            if isEditing, !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .frame(
                        width: MobileCompactAddressBarLayout.clearControlSize.width,
                        height: MobileCompactAddressBarLayout.clearControlSize.height)
            } else if let context, let trail = context.fitted.trail {
                end(trail, in: context)
            }
        }
        .animation(
            reduceMotion
                ? .easeOut(duration: 0.18)
                : offersTranslation ? .spring(duration: 0.42, bounce: 0.08) : .easeOut(duration: 0.16),
            value: offersTranslation
        )
    }

    /// The control at the address's start, with the translation menu beside
    /// it. While there is no page to control, or the address is edited, a
    /// lock or a magnifying glass says what the address is. The bar's editor
    /// shows the control whether or not there is a page.
    @ViewBuilder private var leadingEnd: some View {
        if let context, !isEditing,
            isArranged || pageActions?.isAvailable == true || context.leadWorksWithoutPage
        {
            HStack(spacing: 0) {
                if let lead = context.lead {
                    end(lead, in: context)
                }
                if let page = pageActions?.activePage {
                    BrowserTranslationMenu(translation: page.translation)
                        .gesture(MobileTranslationLongPressGesture(action: page.translation.start))
                        .accessibilityHint("Tap for options. Touch and hold to translate now.")
                        .frame(width: MobileCompactAddressBarLayout.translationControlWidth)
                        .scaleEffect(offersTranslation || reduceMotion ? 1 : 0.4)
                        .offset(x: translationOffset, y: offersTranslation || reduceMotion ? 0 : 3)
                        .opacity(offersTranslation ? 1 : 0)
                        .padding(.leading, MobileCompactAddressBarLayout.translationLeadingGap)
                        .frame(
                            width: offersTranslation ? MobileCompactAddressBarLayout.translationSlotWidth : 0,
                            alignment: .leading
                        )
                        .allowsHitTesting(offersTranslation)
                        .accessibilityHidden(!offersTranslation || isArranged)
                        .zIndex(1)
                }
            }
        } else {
            Image(systemName: isSecure ? "lock.fill" : "magnifyingglass")
                .font(CrestTypography.compactControlGlyph)
                .foregroundStyle(.secondary)
                .frame(width: MobileCompactAddressBarLayout.leadingGlyphWidth)
                .accessibilityHidden(true)
        }
    }

    private func end(_ piece: BarPiece, in context: MobileBarContext) -> some View {
        MobileBarPieceView(piece: piece, context: context, place: .address)
            .modifier(MobileBarPieceEditing(piece: piece, bar: context.bar))
    }

    // MARK: - Actions - Arranging

    /// Whether the bar's editor is open, and whether a finger holds the
    /// address in it, whose place in the bar is open for so long.
    private var isArranged: Bool { context?.bar.editing.isActive == true }
    private var isCarried: Bool { context?.bar.editing.isHolding(.address) == true }

    // MARK: - Actions - Shrinking

    /// The site's name, as the address spells it.
    private var shrunkName: String {
        guard !text.isEmpty else { return String(localized: "Show Toolbar") }
        return (displayAddress.map(BrowserAddressPresentation.init) ?? BrowserAddressPresentation(text)).domain
    }

    /// How the address and the site's name trade places. Reduce Motion keeps
    /// the fade where the shape changes at once.
    private var shrinkingFade: Animation {
        reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.toolbar
    }

    /// One button over the whole capsule and as tall as a finger needs.
    private var growButton: some View {
        Button(action: showToolbar) {
            Color.clear.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(minHeight: CrestLayout.minimumHitTarget)
        .accessibilityLabel("Show Toolbar")
        .accessibilityValue(shrunkName)
        .accessibilityHint("Expands the browser controls")
        .accessibilityIdentifier(BrowserMobileAccessibilityID.collapsedDomainChip)
        .modifier(MobileTabStepActions(step: stepTab, showTabs: context?.showTabsFromAddress))
    }

    // MARK: - Actions - Growing the palette

    /// The bar's frame, carrying the palette's identity while the bar holds
    /// it, so the palette's surface grows out of the bar's glass.
    @ViewBuilder
    private var commandPaletteAnchor: some View {
        if commandPaletteHandoff.fieldHoldsMorph, let commandSurfaceNamespace, let space = browser.shownSpace {
            Color.clear.matchedGeometryEffect(
                id: BrowserCommandSurfaceMorph.commandPalette(spaceID: space.id),
                in: commandSurfaceNamespace,
                properties: .frame,
                anchor: .center,
                isSource: true
            )
        }
    }

    // MARK: - Actions - Reading

    private var displayAddress: AddressLines? {
        pageActions?.activePage?.live.displayAddress ?? browser.shownTab?.displayAddress
    }

    private var offersTranslation: Bool {
        pageActions?.activePage.map { $0.translation.isOffered && !$0.readerModeState.isActive } ?? false
    }

    private var translationOffset: CGFloat {
        guard !offersTranslation, !reduceMotion else { return 0 }
        // Keep the native menu alive before detection, so its construction does
        // not interrupt the animation from the neighboring Page Actions button.
        let distance = MobileCompactAddressBarLayout.pageActionsControlSize.width / 2 + 8 + 22
        return layoutDirection == .leftToRight ? -distance : distance
    }

    private var loadingProgress: CGFloat {
        isLoading ? CGFloat(min(max(progress, 0.04), 1)) : 0
    }

    private var fieldShape: Capsule {
        Capsule()
    }
}
