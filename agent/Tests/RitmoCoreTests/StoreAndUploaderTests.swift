import CSQLite
import XCTest
@testable import RitmoCore

private func makeSegments(_ n: Int, start: Double = 1_800_000_000) -> [Segment] {
    (0..<n).map {
        let t = Date(timeIntervalSince1970: start + Double($0) * 10)
        return Segment(app: AppRef(id: "com.adobe.LightroomClassicCC7", name: "Adobe Lightroom Classic",
                                   site: $0 % 2 == 0 ? "a-fairly-long-name.example.com" : nil),
                       state: .active, start: t, end: t.addingTimeInterval(10),
                       screenOn: $0 % 2 == 0, mouseSeconds: 2.5)
    }
}

private final class FakeServer: Transport {
    var stored: [UUID: Segment] = [:]
    var calls = 0
    var error: Error?
    var loseReply = false
    var interval = 10

    func send(_ segments: [Segment]) async throws -> IngestReply {
        calls += 1
        if let error { throw error }
        for s in segments { stored[s.id] = s }
        if loseReply { throw URLError(.networkConnectionLost) }
        return IngestReply(accepted: segments.count, duplicates: 0, rejected: 0, uploadIntervalMinutes: interval)
    }
}

final class StoreAndUploaderTests: XCTestCase {
    private var directory: URL!
    private var path: String { directory.appendingPathComponent("queue.sqlite").path }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    func testQueueSurvivesReopening() throws {
        let segments = makeSegments(3)
        try SQLiteStore(path: path).append(segments, now: now)
        XCTAssertEqual(try SQLiteStore(path: path).oldest(limit: 10), segments)
    }

    func testQueueFromVersion1IsUpgraded() throws {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TABLE segments (seq INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, app_id TEXT NOT NULL,
              app_name TEXT NOT NULL, state TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL);
            INSERT INTO segments VALUES (1, '\(UUID().uuidString)', 'a', 'A', 'active', 1800000000, 1800000010);
            """, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(1), now: now)
        XCTAssertEqual(try store.oldest(limit: 5).map(\.mouseSeconds), [0, 2.5])
        XCTAssertEqual(try store.oldest(limit: 5).map(\.screenOn), [true, true])
    }

    func testQueueFromVersion1_1IsUpgraded() throws {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, """
            CREATE TABLE segments (seq INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, app_id TEXT NOT NULL,
              app_name TEXT NOT NULL, state TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL,
              screen_on REAL NOT NULL DEFAULT 1, mouse REAL NOT NULL DEFAULT 0);
            INSERT INTO segments VALUES (1, '\(UUID().uuidString)', 'a', 'A', 'active', 1800000000, 1800000010, 0, 4);
            """, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(1), now: now)
        let segments = try store.oldest(limit: 5)
        XCTAssertEqual(segments.map(\.app.site), [nil, "a-fairly-long-name.example.com"])
        XCTAssertEqual(segments.map(\.mouseSeconds), [4, 2.5])
        XCTAssertEqual(segments.map(\.screenOn), [false, true])
    }

    func testDamagedFileIsSetAside() throws {
        try Data(repeating: 7, count: 5000).write(to: URL(fileURLWithPath: path))
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(1), now: now)
        XCTAssertEqual(try store.count(), 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path + ".damaged"))
    }

    func testDropsOldestByCountAndAge() throws {
        let store = try SQLiteStore(path: path, maxRows: 5)
        let segments = makeSegments(8)
        try store.append(segments, now: now)
        XCTAssertEqual(try store.oldest(limit: 10), Array(segments.suffix(5)))
        try store.append(makeSegments(1, start: 1_800_000_000 + 40 * 86400), now: now.addingTimeInterval(40 * 86400))
        XCTAssertEqual(try store.count(), 1)
    }

    func testFullQueueStaysUnder20MB() throws {
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(SQLiteStore.maxRows + 100), now: now)
        XCTAssertEqual(try store.count(), SQLiteStore.maxRows)
        let size = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int)
        XCTAssertLessThan(size, 20_000_000)
    }

    func testUploadsInBatchesAndEmptiesQueue() async throws {
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(1200), now: now)
        let server = FakeServer()
        let result = await Uploader(store: store, transport: server).run()
        XCTAssertEqual(result.outcome, .synced)
        XCTAssertEqual(result.nextDelay, 600)
        XCTAssertEqual(server.calls, 3)
        XCTAssertEqual(server.stored.count, 1200)
        XCTAssertEqual(try store.count(), 0)
    }

    func testEmptyQueueStillChecksIn() async throws {
        let server = FakeServer()
        _ = await Uploader(store: try SQLiteStore(path: path), transport: server).run()
        XCTAssertEqual(server.calls, 1)
    }

    func testOfflineKeepsQueueAndBacksOff() async throws {
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(3), now: now)
        let server = FakeServer()
        server.error = URLError(.notConnectedToInternet)
        let uploader = Uploader(store: store, transport: server)
        var delays: [TimeInterval] = []
        for _ in 0..<7 {
            let result = await uploader.run()
            XCTAssertEqual(result.outcome, .offline)
            delays.append(result.nextDelay)
        }
        XCTAssertEqual(delays, [60, 120, 240, 480, 960, 1800, 1800])
        XCTAssertEqual(try store.count(), 3)
        server.error = nil
        _ = await uploader.run()
        XCTAssertEqual(server.stored.count, 3)
        server.error = URLError(.timedOut)
        let afterReset = await uploader.run()
        XCTAssertEqual(afterReset.nextDelay, 60)
    }

    func testLostReplyResendsTheSameIds() async throws {
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(3), now: now)
        let server = FakeServer()
        server.loseReply = true
        let uploader = Uploader(store: store, transport: server)
        _ = await uploader.run()
        XCTAssertEqual(try store.count(), 3)
        server.loseReply = false
        _ = await uploader.run()
        XCTAssertEqual(server.stored.count, 3)
        XCTAssertEqual(try store.count(), 0)
    }

    func testRevokedDeviceKeepsQueue() async throws {
        let store = try SQLiteStore(path: path)
        try store.append(makeSegments(1), now: now)
        let server = FakeServer()
        server.error = UploadError.unauthorized
        let result = await Uploader(store: store, transport: server).run()
        XCTAssertEqual(result.outcome, .unauthorized)
        XCTAssertEqual(try store.count(), 1)
    }

    func testIntervalIsRememberedAndBadValuesIgnored() async throws {
        let store = try SQLiteStore(path: path)
        let server = FakeServer()
        server.interval = 30
        let first = await Uploader(store: store, transport: server).run()
        XCTAssertEqual(first.nextDelay, 1800)
        server.interval = 0
        let second = await Uploader(store: try SQLiteStore(path: path), transport: server).run()
        XCTAssertEqual(second.nextDelay, 1800)
    }

    /// Runs only when pointed at a real (local) Supabase.
    func testAgainstLocalSupabase() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["RITMO_TEST_URL"].flatMap(URL.init), let key = environment["RITMO_TEST_KEY"],
              let token = environment["RITMO_TEST_TOKEN"] else { throw XCTSkip("RITMO_TEST_URL not set") }
        let segments = makeSegments(2, start: Date().timeIntervalSince1970 - 3600)
        let transport = SupabaseTransport(url: url, publicKey: key, token: token, version: "test")
        let first = try await transport.send(segments)
        XCTAssertEqual(first.accepted, 2)
        let second = try await transport.send(segments)
        XCTAssertEqual(second.accepted, 0)
        XCTAssertEqual(second.duplicates, 2)
        do {
            _ = try await SupabaseTransport(url: url, publicKey: key, token: "wrong", version: "test").send([])
            XCTFail("wrong token accepted")
        } catch { XCTAssertEqual(error as? UploadError, .unauthorized) }
    }
}
