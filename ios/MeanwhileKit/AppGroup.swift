// The app group shared container: the app writes the place-file cache and the place store here so the
// widget extension can read them.
import Foundation

public enum AppGroup {
    /// Must match `com.apple.security.application-groups` in ios/Config/*.entitlements.
    public static let identifier = "group.app.meanwhile.ios"

    /// The shared container. Falls back to the process's Application Support directory when the
    /// entitlement is missing (unit tests without a host, previews), so callers never crash.
    public static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        return fallbackURL
    }

    /// True when the real shared container is available.
    public static var isShared: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil
    }

    private static var fallbackURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("AppGroupFallback", isDirectory: true)
    }

    /// Place files are a cache (rebuildable from the network), so they live under Library/Caches,
    /// which the OS does not back up.
    public static var placeFileCacheURL: URL {
        containerURL.appendingPathComponent("Library/Caches/PlaceFiles", isDirectory: true)
    }

    /// The place store (REQ-PLC-004) lives under Library/Application Support, which the OS backs up.
    public static var placeStoreURL: URL {
        containerURL.appendingPathComponent("Library/Application Support/Places.store")
    }

    /// The place-file cache shared by the app and the widget.
    public static func placeFileCache() -> PlaceFileCache {
        PlaceFileCache(directory: placeFileCacheURL)
    }
}
