import Foundation

/// A daily waking window in local wall-clock minutes since midnight (REQ-DAY-002). `end` may be
/// before `start` for a window that crosses midnight.
public struct WakingWindow: Codable, Equatable, Hashable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    /// 07:00–23:00, the spec's default (REQ-DAY-002 reference case).
    public static let standard = WakingWindow(start: 7 * 60, end: 23 * 60)
}
