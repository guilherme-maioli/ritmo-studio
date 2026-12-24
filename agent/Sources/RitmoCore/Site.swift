/// Reduces a web address to its site name, the only part Ritmo may keep.
public enum Site {
    private static let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789._-")

    /// "https://www.example.com/private?q=1" becomes "example.com".
    /// Returns nil for anything that is not an ordinary web page.
    /// Written by hand because Foundation rewrites international names differently between versions.
    public static func name(fromAddress address: String) -> String? {
        let text = address.lowercased()
        guard let scheme = ["https://", "http://"].first(where: text.hasPrefix) else { return nil }
        // The site ends at the first of these; a login before "@" and a port after ":" are dropped.
        let authority = text.dropFirst(scheme.count).prefix { !"/?#\\".contains($0) }
        var host = authority.split(separator: "@", omittingEmptySubsequences: false).last ?? ""
        host = host.prefix { $0 != ":" }
        if host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        guard (1...253).contains(host.count), host.allSatisfy(allowed.contains),
              let first = host.first, let last = host.last,
              !".-".contains(first), !".-".contains(last) else { return nil }
        return String(host)
    }
}
