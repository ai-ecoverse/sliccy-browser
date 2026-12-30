using CrestCore.Application;

namespace CrestCore.Contracts;

/// Turns the filter list the person added as `Id` on or off.
public sealed record SetCustomFilterList(Guid Id, bool IsOn) : FilterSubscriptionIntent {
    #region Actions - Content blocking

    internal override bool Apply(Device device) => device.ChooseCustomFilterList(Id, IsOn);

    #endregion
}
