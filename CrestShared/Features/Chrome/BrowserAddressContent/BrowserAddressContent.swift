import SwiftUI

struct BrowserAddressContent: View {
    // MARK: - Static Variables

    /// The room a text field keeps around its text, which the centered text
    /// needs beyond its own width.
    private static let textInset: CGFloat = 8

    // MARK: - Variables

    @Binding var text: String
    @Binding var isEditing: Bool
    var displayAddress: AddressLines?
    var focusRequest = 0
    var activate: (() -> Void)?
    var longPressAction: (() -> Void)?
    var editorAccessibilityLabel: LocalizedStringKey = "Address and search"
    var editorAccessibilityIdentifier = "address-field"
    var summaryAccessibilityIdentifier = "address-display"
    var prompt: LocalizedStringKey = "Search or enter website"
    /// The symbol that stands for the prompt where there is no room for the
    /// whole of it, or nil to cut the prompt short.
    var promptSymbol: String?
    /// The field the address centers its text in, when controls on one side
    /// of the address outweigh those on the other. Without it the text centers
    /// between the controls beside it.
    var centeringField: String?
    /// What the shown address swaps on, such as the Space it belongs to.
    /// Another value pops the shown address out and the new one in; an
    /// address being edited stays.
    var swapID: UUID?
    /// How much of the address shows while it is not being edited.
    var display = AddressDisplay.twoLines
    var editorExtension: CGFloat = 0
    let submit: () -> Void

    @Environment(\.browserAddressEdit) private var edit
    @Namespace private var slot
    @State private var domainFrame: CGRect = .zero
    @FocusState private var isFocused: Bool
    @State private var selection: TextSelection?
    /// How much farther the field reaches past the address's leading edge
    /// than past its trailing edge.
    @State private var fieldImbalance: CGFloat = 0
    @State private var width: CGFloat = 0
    @State private var textWidth: CGFloat = 0

    var body: some View {
        Group {
            if isEditing || isFocused {
                addressEditor
            } else {
                #if os(macOS)
                    if let edit {
                        BrowserTopAddressEditor(
                            edit: edit, address: text, domain: presentation.domain, domainFrame: domainFrame,
                            stacked: display.stacksPath && presentation.route != nil
                        ) { hidesDomain in
                            BrowserAddressSwap(swapID: swapID) { addressSummary(hidingDomain: hidesDomain) }
                                .coordinateSpace(name: slot)
                                .padding(.trailing, editorExtension)
                        }
                    } else {
                        BrowserAddressSwap(swapID: swapID) { addressSummary() }
                    }
                #else
                    BrowserAddressSwap(swapID: swapID) { addressSummary() }
                #endif
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { [centeringField] proxy in
            guard let centeringField, let field = proxy.bounds(of: .named(centeringField)) else { return 0 }
            return proxy.size.width - field.minX - field.maxX
        } action: {
            fieldImbalance = $0
        }
        // Only an address that centers in a field measures itself; the others
        // keep their layout free of width and text-width state.
        .onGeometryChange(for: CGFloat.self) { [centeringField] proxy in
            centeringField == nil ? 0 : proxy.size.width
        } action: {
            width = $0
        }
        .onChange(of: isFocused, initial: true) { _, focused in
            if focused { selectAllOnceFocused() }
            guard isEditing != focused else { return }
            isEditing = focused
        }
        .onChange(of: isEditing) { _, editing in
            guard editing != isFocused else { return }
            if editing {
                focusAndSelectAll()
            } else {
                isFocused = false
            }
        }
        .onChange(of: focusRequest, initial: true) { _, request in
            guard request > 0 else { return }
            isEditing = true
            focusAndSelectAll()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: BrowserAddressFocusDismissal.notification
            )
        ) { _ in
            isEditing = false
            isFocused = false
        }
    }

    private var addressEditor: some View {
        centeredInField(
            TextField(
                prompt,
                text: $text,
                selection: $selection
            )
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center),
            measuring: text.isEmpty ? Text(prompt) : Text(verbatim: text)
        )
        #if os(iOS) || os(visionOS)
            // A combined search and address field keeps the ordinary space
            // bar, which URL keyboards remove.
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.default)
            .submitLabel(.go)
        #endif
        .focused($isFocused)
        .onSubmit(submit)
        // Escape puts the address away without opening it, as a click
        // elsewhere does.
        .onKeyPress(.escape) {
            isFocused = false
            return .handled
        }
        .onTapGesture(perform: selectAll)
        .accessibilityLabel(Text(editorAccessibilityLabel))
        .accessibilityIdentifier(editorAccessibilityIdentifier)
    }

    private var presentation: BrowserAddressPresentation {
        (text.isEmpty ? nil : displayAddress).map(BrowserAddressPresentation.init)
            ?? BrowserAddressPresentation(text)
    }

    private func addressSummary(hidingDomain: Bool = false) -> some View {
        Group {
            if let longPressAction {
                addressSummaryButton(presentation, hidingDomain: hidingDomain)
                    .buttonStyle(
                        BrowserAddressLongPressButtonStyle(
                            action: longPressAction
                        )
                    )
                    .accessibilityAction(named: "New Tab", longPressAction)
            } else {
                addressSummaryButton(presentation, hidingDomain: hidingDomain)
                    .buttonStyle(.plain)
            }
        }
        .modifier(BrowserAddressHelp(opensPalette: activate != nil))
        .accessibilityLabel(
            text.isEmpty ? "Address and search" : "Address, \(text)"
        )
        .accessibilityValue(text)
        .accessibilityHint(
            activate == nil
                ? "Opens the address field for editing"
                : "Opens the command palette"
        )
        .accessibilityIdentifier(summaryAccessibilityIdentifier)
    }

    // MARK: - Actions - Address summary

    private func addressSummaryButton(
        _ presentation: BrowserAddressPresentation, hidingDomain: Bool
    ) -> some View {
        Button {
            if let activate {
                activate()
            } else {
                isEditing = true
                focusAndSelectAll()
            }
        } label: {
            centeredInField(
                addressSummaryLabel(presentation, hidingDomain: hidingDomain),
                measuring: addressSummaryLabel(presentation, hidingDomain: hidingDomain)
            )
            .frame(maxWidth: .infinity, alignment: edit?.alignsLeft == true ? .leading : .center)
            .contentShape(.rect)
        }
    }

    @ViewBuilder
    private func addressSummaryLabel(
        _ presentation: BrowserAddressPresentation, hidingDomain: Bool
    ) -> some View {
        if text.isEmpty, let promptSymbol {
            ViewThatFits(in: .horizontal) {
                domainLabel(presentation, hidingDomain: hidingDomain)
                Image(systemName: promptSymbol)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        } else if display.stacksPath {
            VStack(alignment: edit?.alignsLeft == true ? .leading : .center, spacing: -1) {
                domainLabel(presentation, hidingDomain: hidingDomain)

                if let route = presentation.route {
                    Text(route)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .onGeometryChange(for: CGRect.self) { [measures = edit != nil && presentation.route != nil, slot] proxy in
                measures ? proxy.frame(in: .named(slot)) : .zero
            } action: { frame in
                if !frame.isEmpty { domainFrame = frame }
            }
        } else if display.showsPath {
            // The site keeps its room and the path gives way first; a site
            // too long for the field is cut short in its middle.
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                domainLabel(presentation, hidingDomain: hidingDomain)
                    .layoutPriority(1)
                if let route = presentation.route {
                    Text(route)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        } else {
            domainLabel(presentation, hidingDomain: hidingDomain)
        }
    }

    /// The site, cut short in its middle where the field is too narrow, or
    /// the field's prompt, cut short at its end.
    private func domainLabel(_ presentation: BrowserAddressPresentation, hidingDomain: Bool) -> some View {
        domainText(presentation)
            .opacity(hidingDomain ? 0 : 1)
            .font(.callout)
            .onGeometryChange(for: CGRect.self) {
                [measures = edit != nil && !(display.stacksPath && presentation.route != nil), slot] proxy in
                !measures ? .zero : proxy.frame(in: .named(slot))
            } action: {
                if !$0.isEmpty { domainFrame = $0 }
            }
            .lineLimit(1)
            .truncationMode(text.isEmpty ? .tail : .middle)
    }

    private func domainText(_ presentation: BrowserAddressPresentation) -> Text {
        Text(presentation.domain)
            .fontWeight(.semibold)
            .foregroundStyle(text.isEmpty ? .secondary : .primary)
    }

    // MARK: - Actions - Centering

    /// Gives the field's imbalance back on the address's shorter side, so the
    /// text, measured from `label`, sits at the center of the field rather
    /// than of the space between the controls. Text too wide for that keeps
    /// the room it needs.
    @ViewBuilder
    private func centeredInField(
        _ content: some View,
        measuring label: some View
    ) -> some View {
        if centeringField == nil {
            content
        } else {
            content
                .padding(.leading, max(0, -centeringOffset))
                .padding(.trailing, max(0, centeringOffset))
                .background {
                    label
                        .fixedSize()
                        .hidden()
                        .accessibilityHidden(true)
                        .onGeometryChange(for: CGFloat.self, of: \.size.width) { textWidth = $0 }
                }
        }
    }

    /// The padding that centers the text in the field: positive on the
    /// trailing side, negative on the leading side.
    private var centeringOffset: CGFloat {
        let room = max(0, width - textWidth - Self.textInset)
        let offset = min(abs(fieldImbalance), room)
        return fieldImbalance < 0 ? -offset : offset
    }

    // MARK: - Actions - Selection

    private func focusAndSelectAll() {
        Task { @MainActor in
            await Task.yield()
            isFocused = true
            selectAll()
        }
    }

    /// UIKit moves the caret to the end when the field takes focus, so the
    /// selection has to land after that.
    private func selectAllOnceFocused() {
        Task { @MainActor in
            await Task.yield()
            selectAll()
        }
    }

    private func selectAll() {
        guard !text.isEmpty else { return }
        selection = TextSelection(range: text.startIndex..<text.endIndex)
    }
}

/// Names the shown address as Open Location, with its keys, where it opens the
/// command palette as they do.
private struct BrowserAddressHelp: ViewModifier {
    let opensPalette: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if opensPalette {
            content.commandHelp(.openLocation)
        } else {
            content
        }
    }
}

#if DEBUG
    #Preview("Editable address") {
        @Previewable @State var text = "crestbrowser.com"
        @Previewable @State var editing = false
        BrowserAddressContent(text: $text, isEditing: $editing, submit: { editing = false })
            .padding().frame(width: 320)
    }
#endif
