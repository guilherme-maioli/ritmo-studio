import Foundation

/// Adds up how long the pointer was moving. It is told only how long ago the last movement was,
/// never where the pointer is.
public struct MouseMeter {
    /// A late check cannot tell how much of the wait was movement, so it counts for no more than this.
    static let maxStep: TimeInterval = 1.5
    private var last: TimeInterval?
    private var total: TimeInterval = 0

    public init() {}

    /// Call about once a second. `uptime` is any steadily increasing clock.
    public mutating func check(uptime: TimeInterval, secondsSinceMovement: TimeInterval) {
        defer { last = uptime }
        guard let last, uptime > last, secondsSinceMovement <= uptime - last else { return }
        total += min(uptime - last, Self.maxStep)
    }

    /// Checking stopped for a while: do not count the gap.
    public mutating func pause() { last = nil }

    /// Returns the seconds counted since the last call and starts again from zero.
    public mutating func take() -> TimeInterval {
        defer { total = 0 }
        return total
    }
}
