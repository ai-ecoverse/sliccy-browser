using CrestCore.Application;

namespace CrestCore.Contracts;

/// Replaces the person's own filters, in the lists' syntax, which every Space
/// that blocks applies beside the lists. Refused for filters longer than the
/// core keeps.
public sealed record SetCustomFilters(string Text) : FilterSubscriptionIntent {
    #region Actions - Content blocking

    internal override bool Apply(Device device) => device.SetCustomFilters(Text);

    #endregion
}
