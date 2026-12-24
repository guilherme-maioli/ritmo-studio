import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum UploadError: Error, Equatable {
    case unauthorized
    case server(Int)
    case badReply
}

public struct IngestReply: Decodable, Equatable {
    public let accepted: Int
    public let duplicates: Int
    public let rejected: Int
    public let uploadIntervalMinutes: Int
    enum CodingKeys: String, CodingKey {
        case accepted, duplicates, rejected
        case uploadIntervalMinutes = "upload_interval_minutes"
    }

    public init(accepted: Int, duplicates: Int, rejected: Int, uploadIntervalMinutes: Int) {
        self.accepted = accepted
        self.duplicates = duplicates
        self.rejected = rejected
        self.uploadIntervalMinutes = uploadIntervalMinutes
    }
}

public protocol Transport {
    func send(_ segments: [Segment]) async throws -> IngestReply
}

/// Drains the queue and decides when to try next.
public final class Uploader {
    public static let batchSize = 500
    static let intervalKey = "upload_interval_minutes"

    public enum Outcome: Equatable {
        case synced
        case offline
        case unauthorized
    }

    private let store: SegmentStore
    private let transport: Transport
    private var failures = 0

    public init(store: SegmentStore, transport: Transport) {
        self.store = store
        self.transport = transport
    }

    /// Minutes between uploads: the last valid value the server sent, or 10.
    public var intervalMinutes: Int {
        let saved = (try? store.value(for: Self.intervalKey)).flatMap { $0 }.flatMap(Int.init)
        return saved.flatMap { Self.isValid($0) ? $0 : nil } ?? 10
    }

    private static func isValid(_ minutes: Int) -> Bool { (5...60).contains(minutes) }

    /// Sends everything queued; an empty queue still sends one check-in.
    /// Rows leave the queue only after the server has answered for them.
    public func run() async -> (outcome: Outcome, nextDelay: TimeInterval) {
        do {
            var batch: [Segment]
            repeat {
                batch = try store.oldest(limit: Self.batchSize)
                let reply = try await transport.send(batch)
                try store.remove(ids: batch.map(\.id))
                if Self.isValid(reply.uploadIntervalMinutes), reply.uploadIntervalMinutes != intervalMinutes {
                    try store.setValue(String(reply.uploadIntervalMinutes), for: Self.intervalKey)
                }
            } while batch.count == Self.batchSize
            failures = 0
            return (.synced, TimeInterval(intervalMinutes * 60))
        } catch {
            // 1, 2, 4, 8, 16, then every 30 minutes.
            let delay = min(60 * pow(2, Double(min(failures, 10))), 1800)
            failures += 1
            return (error as? UploadError == .unauthorized ? .unauthorized : .offline, delay)
        }
    }
}

/// Calls the `ingest` function in Supabase.
public struct SupabaseTransport: Transport {
    private let endpoint: URL
    private let key: String
    private let token: String
    private let version: String
    private let session: URLSession

    public init(url: URL, publicKey: String, token: String, version: String) {
        endpoint = url.appendingPathComponent("rest/v1/rpc/ingest")
        key = publicKey
        self.token = token
        self.version = version
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    public func send(_ segments: [Segment]) async throws -> IngestReply {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let rows = segments.map { s -> [String: Any] in
            var row: [String: Any] = ["id": s.id.uuidString, "app_id": String(s.app.id.prefix(200)), "app_name": String(s.app.name.prefix(200)),
             "state": s.state.rawValue, "started_at": formatter.string(from: s.start),
             "ended_at": formatter.string(from: s.end), "screen_on": s.screenOn,
             "mouse_seconds": (s.mouseSeconds * 10).rounded() / 10]
            row["site"] = s.app.site
            return row
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["p_token": token, "p_segments": rows, "p_agent_version": version] as [String: Any])

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw UploadError.unauthorized }
        guard status == 200 else { throw UploadError.server(status) }
        guard let reply = try? JSONDecoder().decode(IngestReply.self, from: data) else { throw UploadError.badReply }
        return reply
    }
}
