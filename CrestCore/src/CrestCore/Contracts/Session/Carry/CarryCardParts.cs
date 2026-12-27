namespace CrestCore.Contracts;

/// The parts a carry resting over a card opens on it: where the card stands,
/// and where each part stands within its edges, in the order the card offers
/// them.
public sealed record CarryCardParts(LayoutFrame Card, IReadOnlyList<LayoutFrame> Parts) {
    #region Actions - Placing

    /// `parts` laid out on a card at `card`, further in than `edge` of its
    /// width and height at each side: the folder a carry makes with the tab in
    /// a line over the places beside it, those of a line sharing its width. A
    /// line with no part leaves its room to the other.
    internal static CarryCardParts Opened(LayoutFrame card, double edge, IReadOnlyList<CarryTabPart> parts) {
        var room = card.Inset(top: card.Height * edge, leading: card.Width * edge, bottom: card.Height * edge, trailing: card.Width * edge);
        List<List<CarryTabPart>> lines = [.. parts.GroupBy(part => part.MakesFolder).OrderByDescending(line => line.Key)
            .Select(line => line.ToList())];
        LayoutFrame Placed(CarryTabPart part) {
            int row = lines.FindIndex(line => line.Contains(part));
            double width = room.Width / lines[row].Count, height = room.Height / lines.Count;
            return new(room.X + (lines[row].IndexOf(part) * width), room.Y + (row * height), width, height);
        }
        return new(card, [.. parts.Select(Placed)]);
    }

    #endregion

    #region Actions - Aiming

    /// The part nearest `point`, which is the one under it while it stands
    /// over one.
    internal int Nearest(CarryPoint point) {
        double Distance(LayoutFrame part) {
            double x = point.X - Math.Clamp(point.X, part.X, part.MaxX), y = point.Y - Math.Clamp(point.Y, part.Y, part.MaxY);
            return (x * x) + (y * y);
        }
        return Enumerable.Range(0, Parts.Count).MinBy(index => Distance(Parts[index]));
    }

    #endregion

    #region Actions - Reflecting

    /// The parts as `CarryScene.Reflected` turns the scene the card stands
    /// in, in the order they were. Its own inverse.
    internal CarryCardParts Reflected() => new(Card.Reflected(), [.. Parts.Select(part => part.Reflected())]);

    #endregion
}
