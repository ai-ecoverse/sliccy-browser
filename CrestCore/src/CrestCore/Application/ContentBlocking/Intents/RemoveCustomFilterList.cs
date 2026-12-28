using CrestCore.Application;

namespace CrestCore.Contracts;

/// Removes the filter list the person added as `Id`, and its copy.
public sealed record RemoveCustomFilterList(Guid Id) : FilterSubscriptionIntent {
    #region Actions - Content blocking

    internal override bool Apply(Device device) => device.RemoveCustomFilterList(Id);

    #endregion
}
