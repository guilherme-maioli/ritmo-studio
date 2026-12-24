import AppKit
import RitmoCore

/// Feeds the tracker from macOS and writes finished segments to the queue. Main thread only.
final class Recorder {
    static let sampleInterval: TimeInterval = 15
    /// The pointer is checked every second only while someone is using the Mac.
    static let mouseCheckUntilIdle: TimeInterval = 60

    private let store: SegmentStore
    private var tracker = Tracker()
    private var meter = BusyMeter()
    private var mouse = MouseMeter()
    private var mouseTimer: Timer?
    private var isDisplayOn = System.isDisplayOn()
    private var current: (ref: AppRef, pid: pid_t)?
    private let browser = BrowserReader()
    private var isSampling = false
    private var pauses: Set<String> = []
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    var onWake: () -> Void = {}

    var isWebsiteAccessDenied: Bool { browser.isDenied }
    var isPaused: Bool { !pauses.isEmpty }
    private let logTicks = UserDefaults.standard.bool(forKey: "logTicks")

    init(store: SegmentStore) { self.store = store }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { [weak self] in self?.sample() }
        observe(workspace, NSWorkspace.willSleepNotification) { [weak self] in self?.pause("sleep") }
        observe(workspace, NSWorkspace.didWakeNotification) { [weak self] in
            self?.resume("sleep")
            self?.onWake()
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in self?.setDisplay(on: false) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in self?.setDisplay(on: true) }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.pause("switched user") }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.resume("switched user") }
        let system = DistributedNotificationCenter.default()
        observe(system, Notification.Name("com.apple.screenIsLocked")) { [weak self] in self?.pause("locked") }
        observe(system, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] in self?.resume("locked") }

        let timer = Timer(timeInterval: Self.sampleInterval, repeats: true) { [weak self] _ in self?.sample() }
        timer.tolerance = 5 // lets macOS group wake-ups and save power
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        sample()
    }

    /// Closes the open segment. Called before sleep, lock, logout and quit.
    func finish() {
        sample(readingSite: false) // a slow browser must not delay sleep or logout
        save(tracker.stop())
        meter.reset()
        checkMouse(false)
        current = nil
    }

    func activeSecondsToday() -> TimeInterval {
        guard (try? store.value(for: "active_day")) == Self.today() else { return 0 }
        return (try? store.value(for: "active_seconds")).flatMap { $0 }.flatMap(Double.init) ?? 0
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping () -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in action() }))
    }

    private func pause(_ reason: String) {
        if pauses.isEmpty { finish() }
        pauses.insert(reason)
    }

    private func resume(_ reason: String) {
        pauses.remove(reason)
        sample()
    }

    private func setDisplay(on: Bool) {
        sample() // the time until now belongs to the old state
        isDisplayOn = on
    }

    private func checkMouse(_ enabled: Bool) {
        guard enabled != (mouseTimer != nil) else { return }
        mouseTimer?.invalidate()
        mouseTimer = nil
        mouse.pause()
        guard enabled else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.mouse.check(uptime: ProcessInfo.processInfo.systemUptime,
                              secondsSinceMovement: System.secondsSincePointerMoved())
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
    }

    private func sample(readingSite: Bool = true) {
        guard pauses.isEmpty, !isSampling else { return }
        var front = System.frontmostApp()
        if readingSite, let app = front, let site = readSite(of: app.ref) {
            front = (AppRef(id: app.ref.id, name: app.ref.name, site: site), app.pid)
        }
        guard pauses.isEmpty else { return } // the Mac may have been locked while the browser answered
        let idle = System.idleSeconds()
        // Checking CPU only matters for an editor that has been left alone for a while.
        var busy = false
        if let current, current.ref.isEditor, idle > 30 {
            busy = meter.isBusy(pid: current.pid)
        } else {
            meter.reset()
        }
        let now = Date()
        save(tracker.sample(now: now, app: front?.ref, idleSeconds: idle, busy: busy,
                            screenOn: isDisplayOn, mouseSeconds: mouse.take()))
        checkMouse(isDisplayOn && idle < Self.mouseCheckUntilIdle)
        current = front
        if logTicks { log("\(now.timeIntervalSince1970) idle=\(Int(idle)) busy=\(busy) app=\(front?.ref.id ?? "-")") }
    }

    /// Waiting for the browser can let other events in; they must not start a second sample.
    private func readSite(of app: AppRef) -> String? {
        isSampling = true
        defer { isSampling = false }
        return browser.site(of: app.id)
    }

    private func save(_ segments: [Segment]) {
        guard !segments.isEmpty else { return }
        do {
            try store.append(segments, now: Date())
            let active = segments.filter { $0.state == .active }.reduce(0) { $0 + $1.duration }
            let total = activeSecondsToday() + active
            try store.setValue(Self.today(), for: "active_day")
            try store.setValue(String(total), for: "active_seconds")
        } catch {
            NSLog("Ritmo: could not save activity: \(error)")
        }
    }

    private static func today() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Diagnostic only: `defaults write studio.ritmo.agent logTicks -bool true`.
    private func log(_ line: String) {
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: Files.tickLog) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: Files.tickLog)
        }
    }
}
