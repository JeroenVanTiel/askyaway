import Foundation

/// How long UI tests wait for something that should appear. A wait returns as soon as the element
/// exists, so a generous limit costs nothing locally and absorbs slower CI simulators (cold boot,
/// first launch, shared runners). Waits that expect nothing to appear stay short where they are.
enum UITimeout {
    static let element: TimeInterval = 30
}
