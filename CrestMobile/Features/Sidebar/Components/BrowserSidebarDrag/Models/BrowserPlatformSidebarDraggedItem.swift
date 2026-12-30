/// What a lifted sidebar row does on iOS beyond what every shell shares: it
/// encodes itself as the payload the system's drag session carries.
protocol BrowserPlatformSidebarDraggedItem: Encodable {}
