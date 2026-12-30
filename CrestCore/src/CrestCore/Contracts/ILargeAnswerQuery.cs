namespace CrestCore.Contracts;

/// A query whose answer can take megabytes, which the device may have no
/// memory for at that moment. It is then refused with `NoRoom`, so the app can
/// ask again later instead of stopping.
internal interface ILargeAnswerQuery {
    Rejection NoRoom { get; }
}
