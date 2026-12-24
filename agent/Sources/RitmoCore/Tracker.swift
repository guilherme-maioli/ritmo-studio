import Foundation

public enum ActivityState: String, Equatable {
    case active, idle, processing
}

public struct AppRef: Equatable {
    public let id: String
    public let name: String
    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// Lightroom and Photoshop: the only apps whose CPU use is checked while idle.
    public var isEditor: Bool {
        let id = self.id.lowercased()
        return id.hasPrefix("com.adobe.") && (id.contains("lightroom") || id.contains("photoshop"))
    }
}

public struct Segment: Equatable {
    public let id: UUID
    public let app: AppRef
    public let state: ActivityState
    public let start: Date
    public let end: Date
    public init(id: UUID = UUID(), app: AppRef, state: ActivityState, start: Date, end: Date) {
        self.id = id
        self.app = app
        self.state = state
        self.start = start
        self.end = end
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Turns periodic samples into finished segments. Pure logic: it never reads the clock.
///
/// Time since the last input is provisional. It becomes active when input returns within
/// `idleThreshold`; otherwise all of it, back to the last input, becomes idle or processing.
public struct Tracker {
    public static let idleThreshold: TimeInterval = 5 * 60
    public static let maxSegment: TimeInterval = 5 * 60
    /// macOS can delay background timers. A longer silence means sleep or a clock change.
    public static let maxGap: TimeInterval = 2 * 60
    /// In front while the screen is locked or the screen saver runs: not work.
    static let ignoredApps: Set<String> = ["com.apple.loginwindow", "com.apple.screensaver.engine"]

    private struct Piece {
        var app: AppRef
        var start: Date
        var end: Date
        var busy: Bool
    }

    private var lastSample: Date?
    private var app: AppRef?
    private var pending: [Piece] = []
    private var isIdle = false
    private var open: Segment?

    public init() {}

    /// `app` is in front from `now` on; the time since the previous sample belongs to the previous
    /// app, so call this on every app switch as well as on the timer.
    /// `busy` says whether the previous app used heavy CPU since the previous sample.
    public mutating func sample(now: Date, app newApp: AppRef?, idleSeconds: TimeInterval, busy: Bool) -> [Segment] {
        var finished: [Segment] = []
        defer {
            lastSample = now
            app = newApp.flatMap { Self.ignoredApps.contains($0.id.lowercased()) ? nil : $0 }
        }
        guard let previous = lastSample else { return finished }
        let gap = now.timeIntervalSince(previous)
        guard gap >= 0, gap <= Self.maxGap else { return stop() }

        if let app, gap > 0 {
            pending.append(Piece(app: app, start: previous, end: now, busy: busy))
        }
        let lastInput = now.addingTimeInterval(-max(0, idleSeconds))
        if lastInput > previous {
            isIdle = false
            finished += settle(until: lastInput, idle: false)
        }
        if idleSeconds >= Self.idleThreshold { isIdle = true }
        if isIdle { finished += settle(until: now, idle: true) }
        return finished
    }

    /// Ends recording at the last sample (sleep, lock, quit). Sampling starts afresh afterwards.
    public mutating func stop() -> [Segment] {
        var finished: [Segment] = []
        if let lastSample { finished += settle(until: lastSample, idle: isIdle) }
        if let open { finished.append(open) }
        self = Tracker()
        return finished
    }

    private mutating func settle(until limit: Date, idle: Bool) -> [Segment] {
        var finished: [Segment] = []
        var rest: [Piece] = []
        for var piece in pending {
            if piece.start >= limit {
                rest.append(piece)
                continue
            }
            let end = min(piece.end, limit)
            let state: ActivityState = !idle ? .active : (piece.busy ? .processing : .idle)
            finished += extend(app: piece.app, state: state, start: piece.start, end: end)
            if end < piece.end {
                piece.start = end
                rest.append(piece)
            }
        }
        pending = rest
        return finished
    }

    private mutating func extend(app: AppRef, state: ActivityState, start: Date, end: Date) -> [Segment] {
        var finished: [Segment] = []
        var start = start
        if let current = open {
            if current.app == app, current.state == state, current.end == start {
                start = current.start
                open = Segment(id: current.id, app: app, state: state, start: start, end: end)
            } else {
                finished.append(current)
                open = Segment(app: app, state: state, start: start, end: end)
            }
        } else {
            open = Segment(app: app, state: state, start: start, end: end)
        }
        while let current = open, current.duration >= Self.maxSegment {
            let cut = current.start.addingTimeInterval(Self.maxSegment)
            finished.append(Segment(id: current.id, app: app, state: state, start: current.start, end: cut))
            open = cut < end ? Segment(app: app, state: state, start: cut, end: end) : nil
        }
        return finished
    }
}
