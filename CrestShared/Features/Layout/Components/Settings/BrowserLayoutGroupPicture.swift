import SwiftUI

/// A group drawn large in the editor's settings column: each of its buttons
/// over its part of the room they share. A click picks one, and one dragged
/// goes where the pointer is among the others, which open the spot for it as
/// they do on the canvas.
struct BrowserLayoutGroupPicture: View {
    // MARK: - Types

    /// The button being dragged, how far, where it would go, and the group
    /// with it there.
    private struct Drag: Equatable {
        let id: UUID
        var translation: CGSize = .zero
        var target: LayoutTarget?
        var group: LayoutPiece?
    }

    /// A button of the group, and where it stands in the picture.
    private struct Spot: Identifiable {
        let button: LayoutPiece
        let index: Int
        let frame: CGRect

        var id: UUID { button.id }
    }

    /// A button let go or put back, on its way into its place. Each release
    /// is its own, so the end of one never ends the next.
    private struct Settling: Equatable {
        let id: UUID
        let release = UUID()
    }

    // MARK: - Static Variables

    private static let gap = CrestSpacing.extraSmall

    // MARK: - Variables

    let piece: LayoutPiece
    /// The button picked in the group, or nil while the group itself is.
    let picked: UUID?
    let session: any BrowserLayoutEditing

    @State private var drag: Drag?
    /// The button let go or put back, until it stands in its place again.
    @State private var settling: Settling?
    /// Whether the button was put back while the pointer still holds it, which
    /// then moves nothing until it lets go.
    @State private var isPutBack = false
    @Namespace private var picture
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The button the editor draws over the settings, off its place here.
    private var lifted: UUID? { drag?.id ?? settling?.id }

    private var size: CGSize { session.groupPictureSize }

    private var motion: Animation? { CrestMotion.dragReorder.unlessReducingMotion(reduceMotion) }

    // MARK: - Actions - Presentation

    var body: some View {
        let stood = spots(of: piece)
        let shown = drag?.group.map(spots(of:)) ?? stood
        ZStack(alignment: .topLeading) {
            if let landing = shown.first(where: { $0.id == drag?.id }), drag?.group != nil {
                RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
                    .fill(.primary.opacity(CrestOpacity.dropSlot))
                    .frame(width: landing.frame.width, height: landing.frame.height)
                    .offset(x: landing.frame.minX, y: landing.frame.minY)
                    .transition(.opacity)
            }
            ForEach(stood) { spot in
                // The carried one keeps its place as the others part.
                button(spot, in: (spot.id == drag?.id ? nil : shown.first { $0.id == spot.id }?.frame) ?? spot.frame)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .anchorPreference(key: BrowserLayoutGroupPictureButton.LiftKey.self, value: .bounds) { picture in
            stood.first { $0.id == lifted }.map { lift($0, in: picture) }
        }
        // A tooltip opens past them all, as the group's do in the window.
        .modifier(CrestTooltipCrowding(axis: .vertical))
        .coordinateSpace(.named(picture))
        .frame(maxWidth: .infinity)
        .animation(motion, value: piece)
        .animation(motion, value: drag?.group)
        .onDisappear { if drag != nil { session.buttonReleaser = nil } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Buttons"))
    }

    private func button(_ spot: Spot, in frame: CGRect) -> some View {
        let button = spot.button
        let isLifted = lifted == button.id
        return BrowserLayoutGroupPictureButton(button: button, isPicked: button.id == picked, size: frame.size)
            .animation(nil) { $0.opacity(isLifted ? 0 : 1) }
            .contentShape(.rect)
            .commandHelp(button.part.command, titled: String(localized: button.part.title))
            .gesture(carrying(button))
            .onTapGesture { session.pick(button.id) }
            .padding(.leading, frame.minX)
            .padding(.top, frame.minY)
            // It waits in its place while the editor draws it, so it stands
            // still there once it shows again.
            .transaction { if isLifted { $0.animation = nil } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(button.part.title))
            .accessibilityAddTraits(button.id == picked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { session.pick(button.id) }
            .accessibilityActions {
                if spot.index > 0 {
                    Button("Move Earlier") { session.reorder(button.id, to: spot.index - 1) }
                }
                if spot.index < piece.buttons.count - 1 {
                    Button("Move Later") { session.reorder(button.id, to: spot.index + 1) }
                }
            }
    }

    /// The button that stands at `spot` for the editor to draw over the
    /// settings, off that spot by as far as the pointer has carried it.
    private func lift(_ spot: Spot, in picture: Anchor<CGRect>) -> BrowserLayoutGroupPictureButton.Lift {
        let travel = drag?.translation ?? .zero
        return BrowserLayoutGroupPictureButton.Lift(
            button: spot.button, isPicked: spot.id == picked, isCarried: drag != nil, picture: picture,
            frame: spot.frame.mirrored(in: size.width, reading: direction)
                .offsetBy(dx: travel.width, dy: travel.height))
    }

    // MARK: - Actions - Dragging

    private func carrying(_ button: LayoutPiece) -> some Gesture {
        DragGesture(minimumDistance: session.liftDistance, coordinateSpace: .named(picture))
            .onChanged { value in
                guard !isPutBack else { return }
                if drag == nil { session.buttonReleaser = putBack }
                carry(button, by: value.translation, to: value.location)
            }
            .onEnded { value in
                guard !isPutBack else {
                    isPutBack = false
                    return
                }
                carry(button, by: value.translation, to: value.location)
                let target = drag?.target
                session.buttonReleaser = nil
                session.pick(button.id)
                settle {
                    if let target { session.move(button.id, to: target) }
                }
            }
    }

    /// Carries `button` as far as `translation`, to `location`, and has the
    /// others open the spot the core gives it there. Outside the picture it
    /// goes back where it was.
    private func carry(_ button: LayoutPiece, by translation: CGSize, to location: CGPoint) {
        var drag = drag ?? Drag(id: button.id, target: piece.place(of: button.id), group: piece)
        drag.translation = translation
        // The parts count from the group's leading edge, and the pointer from
        // its left one.
        let point = location.mirrored(in: size.width, reading: direction)
        let room = CGRect(origin: .zero, size: size)
        var target: LayoutTarget?
        if room.contains(point), let carried = piece.standing(button.id, as: UUID()) {
            // There is no beside here: at an end of the picture it stays where
            // it last aimed.
            target =
                session.target(for: carried, in: piece, at: point, after: drag.target)
                ?? drag.target
        }
        if target != drag.target {
            drag.target = target
            drag.group = target.flatMap { session.group(piece, moving: button.id, to: $0) }
        }
        self.drag = drag
    }

    private func putBack() {
        isPutBack = true
        settle()
    }

    /// Lets the carried button go into its place, which `change` may give it
    /// anew. The editor draws it, and moves it, until it stands there to the
    /// point.
    private func settle(_ change: () -> Void = {}) {
        let settling = drag.map { Settling(id: $0.id) }
        self.settling = settling
        withAnimation(motion, completionCriteria: .removed) {
            drag = nil
            change()
        } completion: {
            if self.settling == settling { self.settling = nil }
        }
    }

    // MARK: - Actions - Measuring

    /// The buttons of `group`, each where it stands in the picture.
    private func spots(of group: LayoutPiece) -> [Spot] {
        zip(group.buttons, session.parts(of: group)).enumerated().map { index, part in
            Spot(button: part.0, index: index, frame: frame(of: part.1))
        }
    }

    /// The room `part` of the group takes in the picture, half a gap in from
    /// each of its edges.
    private func frame(of part: CGRect) -> CGRect {
        CGRect(
            x: part.minX * size.width, y: part.minY * size.height, width: part.width * size.width,
            height: part.height * size.height
        )
        .insetBy(dx: Self.gap / 2, dy: Self.gap / 2)
    }
}
