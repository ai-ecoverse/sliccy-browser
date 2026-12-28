using CrestCore.Application;

namespace CrestCore.Contracts;

/// Adds the filter list at `Url`, on, for every Space that blocks; it is
/// downloaded with the next updates the platform makes. One already added
/// changes nothing. Refused for an address that is not https, or past the most
/// lists the core keeps.
public sealed record AddCustomFilterList(Guid Id, string Url) : FilterSubscriptionIntent {
    #region Actions - Content blocking

    internal override bool Apply(Device device) => device.AddCustomFilterList(Id, Url);

    #endregion
}
