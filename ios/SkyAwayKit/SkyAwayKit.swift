// SkyAwayKit: code shared by the app and the widget extension. It re-exports SkyAwayCore (the
// Foundation-only sky model, city search and place-file cache) so both targets import one module.
@_exported import SkyAwayCore
import Foundation

public enum SkyAwayKit {
    /// The framework bundle: holds the sky assets and the string catalog.
    public static let bundle = Bundle(for: BundleToken.self)
}

private final class BundleToken {}
