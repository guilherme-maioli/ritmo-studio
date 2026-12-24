import Foundation

/// Where the agent keeps its data, and the settings it was installed with.
enum Files {
    static let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Ritmo", isDirectory: true)
    static let queue = support.appendingPathComponent("queue.sqlite")
    static let tickLog = support.appendingPathComponent("ticks.log")

    struct Server: Decodable {
        let url: URL
        let publicKey: String
    }

    static func server() -> Server? {
        guard let file = Bundle.main.url(forResource: "server", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Server.self, from: data)
    }

    static func token() -> String? {
        let text = try? String(contentsOf: support.appendingPathComponent("token"), encoding: .utf8)
        let token = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return token.isEmpty ? nil : token
    }

    /// Two copies running at once would count every hour twice.
    static func acquireLock() -> Bool {
        let descriptor = open(support.appendingPathComponent("lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        return descriptor >= 0 && flock(descriptor, LOCK_EX | LOCK_NB) == 0 // held until the process ends
    }
}
