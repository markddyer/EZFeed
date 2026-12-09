import Foundation

/// E16, E20, E61: recipe links. A link is tidied before it is saved, compared or sent anywhere, and checked before
/// every download, redirects included.
public enum SafeLink {
    public enum Refusal: String, Sendable, Equatable {
        /// E20: https only.
        case notHTTPS
        /// E20: never a home-network address or the phone itself.
        case localAddress
        case notALink
    }

    /// E16, E61: the page's public link: https, a lower-case host, no user name or password, no "?" part (tracking
    /// and login codes) and no "#" part. A pasted http link is moved to https (E16), never downloaded as http (E20).
    /// Returns nil for text that is not a web link.
    public static func tidy(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: trimmed), let scheme = parts.scheme?.lowercased(),
              scheme == "https" || scheme == "http", let host = parts.host, !host.isEmpty
        else { return nil }
        parts.scheme = "https"
        parts.host = host.lowercased()
        parts.user = nil
        parts.password = nil
        parts.query = nil
        parts.fragment = nil
        if parts.path.isEmpty { parts.path = "/" }
        // "/recipes/chilli/" and "/recipes/chilli" are the same page (E16).
        if parts.path.count > 1, parts.path.hasSuffix("/") { parts.path.removeLast() }
        return parts.url
    }

    /// E20: may the app download this link? Checked for the first link and again for every redirect.
    public static func refusal(_ url: URL) -> Refusal? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased(), !host.isEmpty else {
            return .notALink
        }
        guard scheme == "https" else { return .notHTTPS }
        return isLocal(host) ? .localAddress : nil
    }

    /// E20: a host that could be the phone, the home network or another private network. Numeric hosts must be an
    /// ordinary public IPv4 address; IPv6 literals are refused (recipe sites never use them).
    static func isLocal(_ host: String) -> Bool {
        var name = host
        if name.hasSuffix(".") { name.removeLast() }
        if name.contains(":") || name.hasPrefix("[") { return true }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty) else { return true }
        let localEndings = ["localhost", "local", "lan", "home", "internal", "intranet", "corp", "arpa", "test",
                            "invalid", "example"]
        if let last = labels.last, localEndings.contains(String(last)) { return true }
        // A numeric last label means an IP address (no top-level domain is all digits).
        guard let last = labels.last, last.allSatisfy(\.isNumber) || last.hasPrefix("0x") else { return false }
        let octets = labels.compactMap { label -> Int? in
            guard label.allSatisfy(\.isNumber), label.count <= 3, let value = Int(label), value <= 255 else { return nil }
            // Leading zeros can mean octal to some readers: refuse them.
            return label.count > 1 && label.hasPrefix("0") ? nil : value
        }
        guard octets.count == 4, labels.count == 4 else { return true }
        return isPrivate(octets)
    }

    static func isPrivate(_ ip: [Int]) -> Bool {
        let (a, b) = (ip[0], ip[1])
        return a == 0 || a == 10 || a == 127 || a >= 224
            || (a == 100 && (64...127).contains(b))
            || (a == 169 && b == 254)
            || (a == 172 && (16...31).contains(b))
            || (a == 192 && b == 168)
            || (a == 192 && b == 0 && ip[2] == 0)
            || (a == 198 && (18...19).contains(b))
    }

    /// E20: the download limits.
    public static let pageBytes = 5 * 1024 * 1024
    public static let photoBytes = 15 * 1024 * 1024
    public static let redirects = 5
    public static let seconds: TimeInterval = 20
}
