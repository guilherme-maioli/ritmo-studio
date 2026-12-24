import XCTest
@testable import RitmoCore

private let lightroom = AppRef(id: "com.adobe.LightroomClassicCC7", name: "Lightroom Classic")
private let photoshop = AppRef(id: "com.adobe.Photoshop", name: "Photoshop")

/// Drives the tracker the way the Mac does: a sample every 15 seconds and on every app switch.
private struct Simulation {
    var tracker = Tracker()
    var now: Double = 0
    var lastInput: Double = 0
    var app: AppRef? = lightroom
    var segments: [Segment] = []

    init(app: AppRef? = lightroom) {
        self.app = app
        sample()
    }

    mutating func sample(busy: Bool = false) {
        segments += tracker.sample(now: Date(timeIntervalSince1970: now), app: app, idleSeconds: now - lastInput, busy: busy)
    }

    mutating func run(_ seconds: Double, typing: Bool, busy: Bool = false, step: Double = 15) {
        let end = now + seconds
        while now < end {
            now = min(now + step, end)
            if typing { lastInput = now }
            sample(busy: busy)
        }
    }

    mutating func switchTo(_ next: AppRef?) {
        app = next
        lastInput = now
        sample()
    }

    mutating func finish() -> [String: Double] {
        segments += tracker.stop()
        return totals
    }

    var totals: [String: Double] {
        segments.reduce(into: [:]) { $0["\($1.app.name) \($1.state.rawValue)", default: 0] += $1.duration }
    }
}

final class TrackerTests: XCTestCase {
    func testContinuousWorkIsActiveAndSplitEveryFiveMinutes() {
        var s = Simulation()
        s.run(720, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 720])
        XCTAssertEqual(s.segments.map(\.duration), [300, 300, 120])
        XCTAssertEqual(Set(s.segments.map(\.id)).count, 3)
        for (a, b) in zip(s.segments, s.segments.dropFirst()) { XCTAssertEqual(a.end, b.start) }
    }

    func testShortPauseCountsAsActive() {
        var s = Simulation()
        s.run(60, typing: true)
        s.run(285, typing: false)
        s.run(60, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 405])
    }

    func testLongPauseIsIdleFromTheLastInput() {
        var s = Simulation()
        s.run(60, typing: true)
        s.run(3600, typing: false)
        s.run(60, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 120, "Lightroom Classic idle": 3600])
    }

    func testBusyEditorIsProcessing() {
        var s = Simulation()
        s.run(60, typing: true)
        s.run(600, typing: false, busy: true)
        s.run(600, typing: false)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 60, "Lightroom Classic processing": 600, "Lightroom Classic idle": 600])
    }

    func testAppSwitchGivesEachAppItsTime() {
        var s = Simulation()
        s.run(100, typing: true)
        s.switchTo(photoshop)
        s.run(50, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 100, "Photoshop active": 50])
    }

    func testStopKeepsAShortPauseAndRestartsClean() {
        var s = Simulation()
        s.run(60, typing: true)
        s.run(60, typing: false)
        s.segments += s.tracker.stop() // lock
        s.now += 90 // shorter than maxGap: only stop() can keep this out
        s.lastInput = s.now
        s.sample()
        s.run(30, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 150])
    }

    func testMissedSleepAddsNoTime() {
        var s = Simulation()
        s.run(60, typing: true)
        s.now += 8 * 3600
        s.lastInput = s.now
        s.sample()
        s.run(60, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 120])
    }

    func testLateTimersLoseNothing() {
        var s = Simulation()
        s.run(1200, typing: true, step: 110)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 1200])
    }

    func testClockMovedBackAddsNoTime() {
        var s = Simulation()
        s.run(60, typing: true)
        s.now -= 3600
        s.lastInput = s.now
        s.sample()
        s.run(30, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 90])
        XCTAssertTrue(s.segments.allSatisfy { $0.duration > 0 })
    }

    func testLockScreenAndNoAppAreNotRecorded() {
        var s = Simulation()
        s.run(30, typing: true)
        s.switchTo(AppRef(id: "com.apple.loginwindow", name: "loginwindow"))
        s.run(60, typing: true)
        s.switchTo(nil)
        s.run(60, typing: true)
        s.switchTo(photoshop)
        s.run(30, typing: true)
        XCTAssertEqual(s.finish(), ["Lightroom Classic active": 30, "Photoshop active": 30])
    }

    func testStartingWhileAlreadyIdle() {
        var s = Simulation(app: nil)
        s.tracker = Tracker()
        s.app = lightroom
        s.lastInput = -1000
        s.sample()
        s.run(60, typing: false)
        XCTAssertEqual(s.finish(), ["Lightroom Classic idle": 60])
    }

    func testRandomDayNeverOverlapsOrInventsTime() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<50 {
            var s = Simulation()
            for _ in 0..<100 {
                if Bool.random(using: &random) { s.switchTo([lightroom, photoshop].randomElement(using: &random)) }
                s.run(Double(Int.random(in: 1...900, using: &random)), typing: Bool.random(using: &random),
                      busy: Bool.random(using: &random), step: Double(Int.random(in: 5...120, using: &random)))
            }
            let total = s.finish().values.reduce(0, +)
            XCTAssertEqual(total, s.now, accuracy: 0.001)
            for (a, b) in zip(s.segments, s.segments.dropFirst()) { XCTAssertLessThanOrEqual(a.end, b.start) }
            XCTAssertTrue(s.segments.allSatisfy { $0.duration > 0 && $0.duration <= Tracker.maxSegment })
        }
    }

    func testMouseTimeStaysWithItsAppAndNeverExceedsDuration() {
        var t = Tracker()
        var out: [Segment] = []
        func at(_ s: Double) -> Date { Date(timeIntervalSince1970: s) }
        out += t.sample(now: at(0), app: lightroom, idleSeconds: 0, busy: false)
        out += t.sample(now: at(100), app: photoshop, idleSeconds: 0, busy: false, mouseSeconds: 40)
        out += t.sample(now: at(200), app: photoshop, idleSeconds: 50, busy: false, mouseSeconds: 20) // moved, then stopped
        out += t.sample(now: at(300), app: photoshop, idleSeconds: 0, busy: false, mouseSeconds: 9999)
        out += t.stop()
        XCTAssertEqual(out.map(\.app), [lightroom, photoshop])
        XCTAssertEqual(out.map(\.duration), [100, 200])
        XCTAssertEqual(out[0].mouseSeconds, 40, accuracy: 0.001)
        XCTAssertEqual(out[1].mouseSeconds, 120, accuracy: 0.001)
    }

    func testMouseTimeSurvivesSplitting() {
        var t = Tracker()
        var out = t.sample(now: Date(timeIntervalSince1970: 0), app: lightroom, idleSeconds: 0, busy: false)
        for i in 1...10 {
            out += t.sample(now: Date(timeIntervalSince1970: Double(i) * 110), app: lightroom, idleSeconds: 0, busy: false, mouseSeconds: 55)
        }
        out += t.stop()
        XCTAssertEqual(out.map(\.mouseSeconds).reduce(0, +), 550, accuracy: 0.001)
        XCTAssertTrue(out.allSatisfy { $0.mouseSeconds <= $0.duration && $0.duration <= 300 })
    }

    func testDisplayOffIsSeparateFromScreenTime() {
        var t = Tracker()
        var out = t.sample(now: Date(timeIntervalSince1970: 0), app: lightroom, idleSeconds: 1000, busy: false)
        out += t.sample(now: Date(timeIntervalSince1970: 60), app: lightroom, idleSeconds: 1060, busy: true, screenOn: true)
        out += t.sample(now: Date(timeIntervalSince1970: 160), app: lightroom, idleSeconds: 1160, busy: true, screenOn: false)
        out += t.stop()
        XCTAssertEqual(out.map(\.screenOn), [true, false])
        XCTAssertEqual(out.map(\.duration), [60, 100])
        XCTAssertEqual(out.map(\.state), [.processing, .processing])
    }

    func testMouseMeterCountsOnlyMovingSeconds() {
        var m = MouseMeter()
        m.check(uptime: 100, secondsSinceMovement: 0) // first check only sets the start
        m.check(uptime: 101, secondsSinceMovement: 0.2)
        m.check(uptime: 102, secondsSinceMovement: 1.2)
        m.check(uptime: 103, secondsSinceMovement: 0.9)
        XCTAssertEqual(m.take(), 2, accuracy: 0.001)
        XCTAssertEqual(m.take(), 0)
        m.check(uptime: 113, secondsSinceMovement: 1) // a late check is capped
        XCTAssertEqual(m.take(), 1.5, accuracy: 0.001)
        m.pause()
        m.check(uptime: 200, secondsSinceMovement: 0)
        XCTAssertEqual(m.take(), 0)
    }

    func testEditorDetection() {
        XCTAssertTrue(lightroom.isEditor)
        XCTAssertTrue(AppRef(id: "com.adobe.mas.lightroomCC", name: "").isEditor)
        XCTAssertTrue(photoshop.isEditor)
        XCTAssertFalse(AppRef(id: "com.adobe.Acrobat.Pro", name: "").isEditor)
    }
}
