import Foundation

/// Keeps pictures of tabs from one launch to the next, where the device has a
/// tab list that draws them. It alone decides which tabs' pictures it keeps.
/// The Mac gives its windows none, and private browsing never has one.
@MainActor
protocol BrowserTabPictureArchiving: AnyObject {
    /// Counts `pictures` among the windows whose pictures follow the archive.
    func join(_ pictures: BrowserTabPictures)
    /// Keeps the picture `pictures` just took of `tabID`, if it may be kept,
    /// and hands it to the other windows.
    func save(_ picture: BrowserTabPicture, of tabID: UUID, from pictures: BrowserTabPictures)
    /// The picture kept of `tabID`, or nil when there is none.
    func picture(of tabID: UUID) async -> BrowserTabPicture?
}
