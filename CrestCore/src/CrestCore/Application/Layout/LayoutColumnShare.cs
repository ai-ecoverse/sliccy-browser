using CrestCore.Contracts;

namespace CrestCore.Application;

/// How the blocks down a side share its height, in an editor and in the
/// window alike. Each stands as tall as it is, and those that grow share
/// what is left. Where the side runs short, what grows gives way first,
/// then the tallest, each no shorter than its least, so nothing is pushed
/// out of the window while anything can still give. What is left is shared
/// by the growing blocks' weights.
internal sealed class LayoutColumnShare(IReadOnlyList<LayoutBlockMeasure> blocks) {
    #region Actions - Sharing

    /// How the blocks share `room`.
    public LayoutColumnPlacement Share(double room) {
        var heights = blocks.Select(block => block.Height).ToArray();
        var over = heights.Sum() - room;
        if (over > 0.5) {
            var order = Enumerable.Range(0, blocks.Count)
                .OrderByDescending(index => blocks[index].Grows)
                .ThenByDescending(index => blocks[index].Height);
            foreach (var index in order) {
                if (over <= 0) break;
                var taken = Math.Min(over, Math.Max(0, heights[index] - blocks[index].Least));
                heights[index] -= taken;
                over -= taken;
            }
        }
        var left = Math.Max(0, room - heights.Sum());
        var growing = Enumerable.Range(0, blocks.Count).Where(index => blocks[index].Grows).ToList();
        double weights = growing.Sum(index => Math.Max(1, blocks[index].Weight));
        foreach (var index in growing) heights[index] += left * Math.Max(1, blocks[index].Weight) / weights;
        return new(heights, growing.Count == 0 ? left : 0);
    }

    #endregion
}
