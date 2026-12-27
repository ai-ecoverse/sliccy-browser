import Foundation

/// The core's edits to a look, and what its appearance page shows for one.
extension SpaceBranding {
    // MARK: - Static Variables

    private static let choiceAnswers = CoreAnswerTable<LookChoices>(capacity: 16)

    /// Answers that carry a painted look for every tile, so few are kept.
    private static let galleryAnswers = CoreAnswerTable<LookChoices>(capacity: 8)
    private static let starterCrestAnswers = CoreAnswerTable<LookStarterCrests>(capacity: 8)

    // MARK: - Variables

    /// What the look has chosen, as the core reads it, without a gallery.
    var choices: LookChoicesAnswer { Self.choiceAnswers.answer(to: LookChoices(look: self, step: nil)) }

    /// Every house's crest as the look would wear it for its icon.
    var starterCrests: [StarterCrestTile] {
        Self.starterCrestAnswers.answer(to: LookStarterCrests(look: self)).crests
    }

    // MARK: - Actions - Galleries

    /// The galleries of the parts More Customization picks at `step`, every
    /// tile painted.
    func galleries(at step: CrestStudioStep) -> [CrestPartGallery] {
        Self.galleryAnswers.answer(to: LookChoices(look: self, step: step)).galleries
    }

    // MARK: - Actions - Editing

    /// This look with `edit` applied, as a Space keeps it. A core that cannot
    /// answer keeps the look as it is.
    func edited(by edit: SpaceLookEdit) -> SpaceBranding {
        (try? CrestCore.answer(EditedLook(look: self, lookEdit: edit))) ?? self
    }
}

extension LookChoices: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(look)
        hasher.combine(step)
    }
}

extension LookStarterCrests: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(look)
    }
}
