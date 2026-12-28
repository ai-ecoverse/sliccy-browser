using CrestCore.Application;

namespace CrestCore.Contracts;

/// A choice of the person's that changes what the device blocks with: the
/// level, the lists it subscribes to, or their own filters. One that changes
/// nothing publishes nothing.
public abstract record FilterSubscriptionIntent : Intent {
    #region Abstract Methods

    /// Makes the choice on `device` and answers whether it changed anything.
    internal abstract bool Apply(Device device);

    #endregion

    #region Actions - Content blocking

    internal override IReadOnlyList<Change> Route(CrestApp app) => app.ChangeFilters(() => Commit(app));

    /// Makes the choice and brings the filter lists up to date with it.
    /// Answers whether it changed anything.
    internal bool Commit(CrestApp app) {
        if (!Apply(app.Device)) return false;
        app.Filters.SubscriptionsChanged();
        return true;
    }

    #endregion
}
