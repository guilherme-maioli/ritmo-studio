import Foundation

public enum ActivityState: String, Equatable {
    case active, idle, processing
}

public struct AppRef: Equatable {
    public let id: String
    public let name: String
    /// The website in front, when the app is a browser Ritmo can read. A new site counts as a new app.
    public let site: String?
    public init(id: String, name: String, site: String? = nil) {
        self.id = id
        self.name = name
        self.site = site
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
    /// False while the display is off, for example during an overnight export.
    public let screenOn: Bool
    /// How long the pointer was moving. Never more than the duration.
    public let mouseSeconds: TimeInterval
    public init(id: UUID = UUID(), app: AppRef, state: ActivityState, start: Date, end: Date,
                screenOn: Bool = true, mouseSeconds: TimeInterval = 0) {
        self.id = id
        self.app = app
        self.state = state
        self.start = start
        self.end = end
        self.screenOn = screenOn
        self.mouseSeconds = mouseSeconds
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
        var screenOn: Bool
        var mouse: TimeInterval
    }

    private var lastSample: Date?
    private var app: AppRef?
    private var pending: [Piece] = []
    private var isIdle = false
    private var open: Segment?

    public init() {}

    /// `app` is in front from `now` on; the time since the previous sample belongs to the previous
    /// app, so call this on every app switch as well as on the timer.
    /// `busy`, `screenOn` and `mouseSeconds` also describe the time since the previous sample.
    public mutating func sample(now: Date, app newApp: AppRef?, idleSeconds: TimeInterval, busy: Bool,
                                screenOn: Bool = true, mouseSeconds: TimeInterval = 0) -> [Segment] {
        var finished: [Segment] = []
        defer {
            lastSample = now
            app = newApp.flatMap { Self.ignoredApps.contains($0.id.lowercased()) ? nil : $0 }
        }
        guard let previous = lastSample else { return finished }
        let gap = now.timeIntervalSince(previous)
        guard gap >= 0, gap <= Self.maxGap else { return stop() }

        if let app, gap > 0 {
            pending.append(Piece(app: app, start: previous, end: now, busy: busy, screenOn: screenOn,
                                 mouse: min(max(mouseSeconds, 0), gap)))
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
            // Movement is input, so all of it happened before the limit set by the last input.
            let mouse = min(piece.mouse, end.timeIntervalSince(piece.start))
            finished += extend(piece, state: state, end: end, mouse: mouse)
            if end < piece.end {
                piece.start = end
                piece.mouse = 0
                rest.append(piece)
            }
        }
        pending = rest
        return finished
    }

    private mutating func extend(_ piece: Piece, state: ActivityState, end: Date, mouse: TimeInterval) -> [Segment] {
        var finished: [Segment] = []
        if let current = open, current.app != piece.app || current.state != state
            || current.screenOn != piece.screenOn || current.end != piece.start {
            finished.append(current)
            open = nil
        }
        var start = piece.start
        var mouse = mouse
        while start < end {
            let id = open?.id ?? UUID()
            let segmentStart = open?.start ?? start
            let cut = min(end, segmentStart.addingTimeInterval(Self.maxSegment))
            let share = mouse * cut.timeIntervalSince(start) / end.timeIntervalSince(start)
            let segment = Segment(id: id, app: piece.app, state: state, start: segmentStart, end: cut,
                                  screenOn: piece.screenOn, mouseSeconds: (open?.mouseSeconds ?? 0) + share)
            if segment.duration >= Self.maxSegment {
                finished.append(segment)
                open = nil
            } else {
                open = segment
            }
            mouse -= share
            start = cut
        }
        return finished
    }
}
