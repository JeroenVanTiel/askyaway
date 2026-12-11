import Foundation

public extension WakingWindow {
    /// The SkyAwayCore form used by `CallWindow` (REQ-DAY-002, REQ-DAY-003).
    var hours: WakingHours { WakingHours(start: start, end: end) }
}
