import WidgetKit

/// Asks WidgetKit to rebuild the place widget's timeline after its inputs change: a place file
/// written to the app-group cache, or places added, renamed, reordered or deleted.
enum WidgetReloader {
    /// Must match the widget's `kind` in ios/MeanwhileWidget (S10).
    static let placeWidgetKind = "app.meanwhile.place"

    static func placesOrDataChanged() {
        WidgetCenter.shared.reloadTimelines(ofKind: placeWidgetKind)
        // Siri and Spotlight learn the current place names (REQ-SYS-001).
        MeanwhileShortcuts.updateAppShortcutParameters()
    }
}
