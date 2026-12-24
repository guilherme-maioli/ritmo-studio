import AppKit
import Darwin
import RitmoCore

/// Everything read from macOS. None of these calls should need a privacy permission;
/// reading the website does, and lives in Browser.swift.
enum System {
    static func frontmostApp() -> (ref: AppRef, pid: pid_t)? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let name = app.localizedName ?? app.bundleIdentifier ?? "Unknown"
        return (AppRef(id: app.bundleIdentifier ?? "unknown.\(name)", name: name), app.processIdentifier)
    }

    /// Seconds since any mouse, keyboard or tablet input. The combined state also counts events
    /// posted by drivers, which is how some pen tablets report.
    static func idleSeconds() -> TimeInterval {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// Seconds since the pointer last moved, by mouse, trackpad or pen, including dragging.
    /// Only the time is read, never the position.
    static func secondsSincePointerMoved() -> TimeInterval {
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .tabletPointer]
        return types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? .infinity
    }

    static func isDisplayOn() -> Bool { CGDisplayIsAsleep(CGMainDisplayID()) == 0 }

    /// Total CPU seconds a process has used, or nil when macOS will not say.
    static func cpuSeconds(pid: pid_t) -> Double? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return nil }
        // Reported in Mach ticks, which are not nanoseconds on Apple Silicon.
        return Double(info.ri_user_time + info.ri_system_time) * secondsPerTick
    }

    private static let secondsPerTick: Double = {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(timebase.numer) / Double(timebase.denom) / 1e9
    }()
}

/// Says whether an app used at least half a CPU core since it was last asked.
struct BusyMeter {
    static let threshold = 0.5
    private var last: (pid: pid_t, cpu: Double, time: TimeInterval)?

    mutating func isBusy(pid: pid_t) -> Bool {
        let time = ProcessInfo.processInfo.systemUptime
        guard let cpu = System.cpuSeconds(pid: pid) else {
            last = nil
            return false
        }
        defer { last = (pid, cpu, time) }
        guard let last, last.pid == pid, time - last.time > 1 else { return false }
        return (cpu - last.cpu) / (time - last.time) >= Self.threshold
    }

    mutating func reset() { last = nil }
}
