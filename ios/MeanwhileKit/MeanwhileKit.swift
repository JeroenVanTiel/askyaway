// MeanwhileKit: code shared by the app and the widget extension. It re-exports MeanwhileCore (the
// Foundation-only sky model, city search and place-file cache) so both targets import one module.
@_exported import MeanwhileCore
import Foundation

public enum MeanwhileKit {
    /// The framework bundle: holds the sky assets and the string catalog.
    public static let bundle = Bundle(for: BundleToken.self)
}

private final class BundleToken {}
