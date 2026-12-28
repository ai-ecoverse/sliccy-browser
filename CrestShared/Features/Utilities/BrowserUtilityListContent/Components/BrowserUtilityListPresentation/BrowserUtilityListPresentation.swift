import SwiftUI

/// A utility list in its state: loading until the core's answer for the
/// Space arrives, then its rows or tiles, or why it is empty. Each list of
/// the Space is drawn afresh rather than from another's rows, so a long one
/// measures only the rows on screen, never every row it gains.
struct BrowserUtilityListPresentation: View {
    /// The request `answer` was given for, or nil while the list loads.
    let presentationRequest: BrowserUtilityListRequest?
    let answer: BrowserUtilityListAnswer?
    /// The downloads as their rows show them now.
    let downloadRows: [DownloadRowPresentation]
    let actions: BrowserUtilityListActions
    let dismissOnBlankSpace: (() -> Void)?
    var layout: LibraryLayout = .list

    #if os(macOS)
        @State private var retainedList = RetainedListSnapshot()

        private final class RetainedListSnapshot {
            var surface: BrowserUtilitySurface = .library
            var sections: [BrowserUtilityListSection] = []
        }
    #endif

    var body: some View {
        presentedBody
            .environment(\.libraryMarksRecords, presentationRequest?.surface.mixesRecords == true)
    }

    @ViewBuilder
    private var presentedBody: some View {
        #if os(macOS)
            if layout == .list {
                macListBody
            } else {
                standardBody
            }
        #else
            standardBody
        #endif
    }

    #if os(macOS)
        /// Keeps the recycled list container mounted across empty surfaces
        /// (such as an empty Downloads tab) so clicking `All` -> `Downloads` ->
        /// `History` never tears down and recreates the host `NSScrollView`.
        @ViewBuilder
        private var macListBody: some View {
            if let presentationRequest, let answer {
                let sections = visibleSections(for: presentationRequest, answer: answer)
                let retained = updatedRetention(
                    surface: presentationRequest.surface,
                    sections: sections
                )
                ZStack {
                    if !retained.sections.isEmpty {
                        BrowserUtilityListSectionList(
                            surface: retained.surface,
                            sections: retained.sections,
                            assignment: presentationRequest.assignment,
                            actions: actions,
                            dismissOnBlankSpace: dismissOnBlankSpace
                        )
                        .opacity(sections.isEmpty ? 0 : 1)
                        .allowsHitTesting(!sections.isEmpty)
                        .accessibilityHidden(sections.isEmpty)
                    }

                    if sections.isEmpty {
                        if let empty = answer.empty {
                            BrowserUtilityListEmptyState(empty: empty, dismiss: dismissOnBlankSpace)
                        } else {
                            BrowserUtilityListBlankState(dismiss: dismissOnBlankSpace)
                        }
                    }
                }
            } else {
                BrowserUtilityListBlankState(dismiss: dismissOnBlankSpace)
            }
        }

        private func updatedRetention(
            surface: BrowserUtilitySurface,
            sections: [BrowserUtilityListSection]
        ) -> (surface: BrowserUtilitySurface, sections: [BrowserUtilityListSection]) {
            if !sections.isEmpty {
                retainedList.surface = surface
                retainedList.sections = sections
                return (surface, sections)
            }
            return (retainedList.surface, retainedList.sections)
        }
    #endif

    @ViewBuilder
    private var standardBody: some View {
        if let presentationRequest, let answer {
            let sections = visibleSections(for: presentationRequest, answer: answer)
            if !sections.isEmpty {
                if layout == .grid {
                    BrowserUtilityListSectionGrid(
                        surface: presentationRequest.surface,
                        sections: sections,
                        assignment: presentationRequest.assignment,
                        actions: actions,
                        dismissOnBlankSpace: dismissOnBlankSpace
                    )
                    .id(presentationRequest.listing)
                } else {
                    BrowserUtilityListSectionList(
                        surface: presentationRequest.surface,
                        sections: sections,
                        assignment: presentationRequest.assignment,
                        actions: actions,
                        dismissOnBlankSpace: dismissOnBlankSpace
                    )
                    .id(presentationRequest.listing)
                }
            } else if let empty = answer.empty {
                BrowserUtilityListEmptyState(empty: empty, dismiss: dismissOnBlankSpace)
            } else {
                // Its last downloads went since the core answered; the next
                // answer says why the list is empty.
                BrowserUtilityListBlankState(dismiss: dismissOnBlankSpace)
            }
        } else {
            BrowserUtilityListBlankState(dismiss: dismissOnBlankSpace)
        }
    }

    private func visibleSections(
        for presentationRequest: BrowserUtilityListRequest,
        answer: BrowserUtilityListAnswer
    ) -> [BrowserUtilityListSection] {
        BrowserUtilityListReconciliation.sections(
            answer.sections,
            // The rows may still be another of the Space's lists for a
            // moment, answered for that list's surface.
            surface: presentationRequest.surface,
            downloadRows: downloadRows
        )
    }
}
