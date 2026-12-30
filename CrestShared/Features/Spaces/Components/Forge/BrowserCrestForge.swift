import SwiftUI

/// A Space's appearance, in the order a person shapes it: its crest or icon
/// on the Space's own sidebar field, then the templates, each a full set of
/// icon and colors, then the colors that refine it, presets or any color by
/// hex code, then the icon on its own, a crest in the Space's colors or a
/// plain symbol or emoji, which never changes the colors. More Customization
/// is a page of its own that holds the rest, under the stage again with a
/// color for each part of the crest: the sidebar's pattern and finish, and
/// the parts of the crest.
struct BrowserCrestForge: View {
    @Binding var branding: SpaceBranding
    @Binding var symbol: String
    /// The part of the crest More Customization shows.
    @Binding var step: CrestStudioStep
    /// The Space's name, for a page that doesn't already let a person edit it.
    var name: Binding<String>? = nil
    /// Set to put that name into editing, which clears it.
    var requestsRename: Binding<Bool> = .constant(false)
    /// Whether More Customization lists the crest's parts, each opening on a
    /// page of its own, in place of the step bar: a phone has no room for six
    /// segments.
    var listsSteps = false
    /// Whether this is the whole page rather than one part's own page.
    var showsStepBar = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var initialAppearance: SpaceBranding?
    @State private var history: [SpaceBranding] = []
    @State private var editingStart: SpaceBranding?
    /// The look Undo put back, which is not itself a change to remember.
    @State private var restoredBranding: SpaceBranding?
    /// Whether the page shows More Customization in place of the Appearance
    /// page, as a page a person goes into and back out of.
    @State private var showsMore = false

    private var context: BrowserCrestStudioContext {
        BrowserCrestStudioContext(
            branding: $branding,
            defaults: branding.choices.startingLook ?? initialAppearance ?? branding,
            galleryLook: editingStart ?? branding, step: step)
    }

    private var isCrest: Bool { branding.iconStyle == .layeredCrest }

    var body: some View {
        BrowserSettingsPane(.spaces) {
            if !showsStepBar {
                stepSections
            } else if showsMore {
                morePage
            } else {
                page
            }
        }
        // Going into More Customization or back out starts at its top.
        .id(showsMore)
        #if os(iOS) || os(visionOS)
            .modifier(
                BrowserCrestForgeStepPages(isEnabled: listsSteps) { step in
                    BrowserCrestForge(branding: $branding, symbol: $symbol, step: .constant(step), showsStepBar: false)
                        .navigationTitle(Text(step.title))
                        .navigationBarTitleDisplayMode(.inline)
                })
        #endif
        #if os(macOS)
            .environment(\.browserSettingsColumnWidth, BrowserCrestForgeMetrics.columnWidth)
        #endif
        .environment(
            \.crestStudioEditingChanged,
            BrowserCrestStudioEditingAction { editing in
                // A drag is one change to undo, and the galleries keep their
                // compositions while it runs.
                if editing {
                    if editingStart == nil { editingStart = branding }
                } else if let start = editingStart {
                    editingStart = nil
                    if start != branding { remember(start) }
                }
            }
        )
        .onAppear { if initialAppearance == nil { initialAppearance = branding } }
        .onChange(of: branding) { previous, current in
            if let restored = restoredBranding {
                restoredBranding = nil
                if current == restored { return }
            }
            guard editingStart == nil else { return }
            remember(previous)
        }
        .accessibilityIdentifier("space-customization-controls")
    }

    // MARK: - Page

    @ViewBuilder private var page: some View {
        Section {
            BrowserSpaceTemplatePicker(branding: $branding, offersUndo: true)
        } header: {
            VStack(alignment: .leading, spacing: BrowserCrestForgeMetrics.stageHeadingSpacing) {
                stageHeader
                CrestSettingsSectionHeading(title: "Templates")
            }
            .textCase(nil)
        } footer: {
            Text("A template sets the icon and colors together.")
        }
        Section {
            BrowserSpaceColorWells(branding: $branding)
            BrowserSpacePalettePicker(branding: $branding)
        } header: {
            CrestSettingsSectionHeading(title: "Colors")
        }
        Section {
            BrowserSpaceIconPicker(branding: $branding, symbol: $symbol)
        } header: {
            CrestSettingsSectionHeading(title: "Icon")
        }
        Section {
            Button {
                withAnimation(CrestMotion.surface.unlessReducingMotion(reduceMotion)) { showsMore = true }
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    Text("More Customization")
                    Spacer(minLength: CrestSpacing.small)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("more-customization")
        }
    }

    /// More Customization: the way back to the Appearance page, the stage
    /// again with a color for each part of the crest, then the sidebar and
    /// the crest's parts.
    @ViewBuilder private var morePage: some View {
        Section {
            sidebarPatterns
        } header: {
            VStack(alignment: .leading, spacing: BrowserCrestForgeMetrics.stageHeadingSpacing) {
                moreHeading
                stageHeader
                CrestSettingsSectionHeading(title: "Sidebar")
            }
            .textCase(nil)
        }
        sidebarSettings
        if isCrest {
            crestSections
        }
    }

    /// More Customization's name, after the way back to the Appearance page.
    private var moreHeading: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(CrestMotion.surface.unlessReducingMotion(reduceMotion)) { showsMore = false }
            } label: {
                Label("Appearance", systemImage: "chevron.backward")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(CrestChromeButtonStyle())
            .labelStyle(.iconOnly)
            .help(Text("Appearance"))
            .accessibilityLabel(Text("Back to Appearance"))
            .accessibilityIdentifier("more-customization-back")
            Text("More Customization")
                .font(CrestTypography.display(20))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The stage heads the page's first section, outside the grouped boxes,
    /// so the crest sits on the Space's field alone.
    private var stageHeader: some View {
        BrowserCrestForgeStage(
            branding: $branding, symbol: symbol, showsCrestColors: showsMore || !showsStepBar, name: name,
            requestsRename: requestsRename,
            canUndo: !history.isEmpty, shuffle: shuffle, undo: undo,
            openStep: { opened in
                step = opened
                showsMore = true
            }
        )
        .textCase(nil)
        .padding(.bottom, CrestSpacing.extraSmall)
    }

    // MARK: - Sidebar

    private var sidebarPatterns: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80), spacing: CrestSpacing.small)], spacing: CrestSpacing.small
        ) {
            ForEach(SpaceBannerPattern.all, id: \.self) { pattern in
                patternChoice(pattern)
            }
        }
        .padding(.vertical, CrestSpacing.extraSmall)
        .accessibilityIdentifier("space-sidebar-patterns")
    }

    private var sidebarSettings: some View {
        Section {
            ForEach(BrowserCrestStudioLookSlider.all, id: \.number) { slider in
                BrowserCrestStudioSlider(
                    title: slider.title, value: context.number(slider), readout: slider.readout)
            }
            textColor
        }
    }

    private func patternChoice(_ pattern: SpaceBannerPattern) -> some View {
        let wearing = SpaceLookEdit.bannerPatternEdit(BannerPatternEdit(pattern: pattern))
        return BrowserCrestStudioChoice(
            title: String(localized: pattern.title), selected: branding.choices.wornPattern == pattern
        ) {
            branding = branding.edited(by: wearing)
        } artwork: {
            BrowserSpaceBannerBackground(look: context.galleryLook.edited(by: wearing).painted)
                .frame(width: 56, height: 48)
                .clipShape(.rect(cornerRadius: CrestRadius.compact))
        }
    }

    private var textColor: some View {
        let text = context.textColor
        return CrestSettingRow("Text", setting: text.resettable("Text")) {
            Picker("Text", selection: text.binding) {
                ForEach(SpaceTextColorMode.all, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            #if os(macOS)
                .fixedSize()
            #endif
        }
    }

    // MARK: - Crest

    @ViewBuilder private var crestSections: some View {
        if listsSteps {
            Section {
                ForEach(branding.choices.steps, id: \.step) { chosen in
                    NavigationLink(value: chosen.step) {
                        LabeledContent {
                            Text(chosen.summary)
                        } label: {
                            Label {
                                Text(chosen.step.title)
                            } icon: {
                                Image(systemName: chosen.step.symbol)
                            }
                        }
                    }
                    .accessibilityIdentifier("space-forge-step-\(chosen.step.name)")
                }
                spaceColorsRow
            } header: {
                CrestSettingsSectionHeading(title: "Crest")
            }
        } else {
            stepSections
            Section { spaceColorsRow }
        }
    }

    /// Gives a crest with colors of its own the Space's back.
    @ViewBuilder private var spaceColorsRow: some View {
        if !branding.choices.crestFollowsSpace {
            LabeledContent("The crest has colors of its own.") {
                Button("Use Space Colors") {
                    branding = branding.edited(by: .followSpaceColorsEdit(FollowSpaceColorsEdit()))
                }
            }
            .crestFormRowButtons()
        }
    }

    /// The part of the crest chosen, under the crest's heading and step bar,
    /// or on its own page under the stage: its gallery, or for the emblem the
    /// controls of its own.
    private var stepSections: some View {
        Section {
            if step == .emblem {
                BrowserCrestStudioEmblem(context: context)
            } else {
                gallery
            }
        } header: {
            stepHeader
        }
    }

    private var stepHeader: some View {
        Group {
            if showsStepBar {
                VStack(alignment: .leading, spacing: 10) {
                    CrestSettingsSectionHeading(title: "Crest")
                    BrowserPlatformCrestForgeStepBar(step: $step, disabledSteps: [])
                }
            } else {
                stageHeader
            }
        }
        .textCase(nil)
    }

    private var gallery: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80), spacing: CrestSpacing.small)], spacing: CrestSpacing.small
        ) {
            ForEach(context.galleries.flatMap(\.tiles), id: \.name) { tile in
                BrowserCrestStudioChoice(title: tile.title, selected: tile.isWorn) {
                    context.edit(tile.edit)
                } artwork: {
                    BrowserSpaceCrestIcon(
                        look: tile.preview, size: BrowserCrestForgeMetrics.tileCrestSize, rasterizesLayers: false
                    )
                    .equatable()
                }
            }
        }
        .padding(.vertical, CrestSpacing.extraSmall)
        .accessibilityIdentifier("space-forge-gallery")
        // Two steps can offer a choice of the same name, which is not the same tile.
        .id(step)
    }

    // MARK: - History

    private func remember(_ previous: SpaceBranding) {
        history.append(previous)
        if history.count > BrowserCrestForgeHistory.limit { history.removeFirst() }
    }

    private func undo() {
        guard let previous = history.popLast() else { return }
        restoredBranding = previous
        branding = previous
    }

    /// A new crest and colors from the parts More Customization offers.
    private func shuffle() {
        branding = branding.edited(by: .shuffleEdit(ShuffleEdit(seed: Int(Int32.random(in: 0...Int32.max)))))
    }
}

private enum BrowserCrestForgeHistory {
    static let limit = 40
}

#if os(iOS) || os(visionOS)
    /// Opens a listed part on a page of its own, where More Customization
    /// lists the crest's parts.
    private struct BrowserCrestForgeStepPages<Page: View>: ViewModifier {
        let isEnabled: Bool
        @ViewBuilder let page: (CrestStudioStep) -> Page

        func body(content: Content) -> some View {
            if isEnabled {
                content.navigationDestination(for: CrestStudioStep.self, destination: page)
            } else {
                content
            }
        }
    }
#endif
