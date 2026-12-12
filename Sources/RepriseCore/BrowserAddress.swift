import Foundation

/// Browser addresses as they are stored: web pages only, without fragments, sign-in parts or
/// query values that look like secrets, so a saved address never carries a login link's token.
public enum BrowserAddress {
    static let secretNames = ["token", "secret", "password", "passwd", "passcode", "pwd", "auth", "session", "signature", "credential",
                              "apikey", "api_key", "accesskey", "access_key", "privatekey", "private_key",
                              "otp", "jwt", "saml", "ticket", "bearer", "cookie"]
    /// Short names that are secrets only as the whole name, such as a meeting's zak and tk or a share link's rlkey.
    static let secretExact: Set<String> = ["key", "code", "sig", "state", "nonce", "sid", "pin", "pass", "hash", "k",
                                           "zak", "tk", "rlkey", "resourcekey"]

    /// Whether a parameter of this name carries something that opens a page, a meeting or an account.
    static func isSecret(_ name: String) -> Bool {
        let name = name.lowercased()
        return secretExact.contains(name) || secretNames.contains(where: name.contains)
    }

    public static func sanitized(_ raw: String) -> String? { sanitized(raw, depth: 0) }

    private static func sanitized(_ raw: String, depth: Int) -> String? {
        let raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.utf8.count <= 16 * 1024, var parts = URLComponents(string: raw),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty else { return nil }
        parts.user = nil; parts.password = nil; parts.fragment = nil
        // A path segment can carry parameters of its own, such as ";jsessionid=..." after a page name.
        if parts.percentEncodedPath.contains(";") {
            parts.percentEncodedPath = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).map { segment -> String in
                let pieces = segment.split(separator: ";", omittingEmptySubsequences: false)
                let kept = pieces.dropFirst().filter { piece in !isSecret(String(piece.prefix(while: { $0 != "=" }))) }
                return (pieces.prefix(1) + kept).joined(separator: ";")
            }.joined(separator: "/")
        }
        if let items = parts.queryItems {
            let kept = items.compactMap { item -> URLQueryItem? in
                guard !isSecret(item.name) else { return nil }
                // An address carried as a value, such as the page to open after signing in, is cleaned the same way.
                guard let value = item.value,
                      value.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil else { return item }
                guard depth < 2, let inner = sanitized(value, depth: depth + 1) else { return nil }
                return URLQueryItem(name: item.name, value: inner)
            }
            parts.queryItems = kept.isEmpty ? nil : kept
        }
        guard let address = parts.string else { return nil }
        return String(address.prefix(2_048))
    }

    /// Host and path for display and AI provenance; the query stays out.
    public static func short(_ address: String) -> String {
        guard let parts = URLComponents(string: address), let host = parts.host else { return String(address.prefix(120)) }
        let path = parts.path == "/" ? "" : parts.path
        return String((host.hasPrefix("www.") ? String(host.dropFirst(4)) : host) + path).prefix(160).description
    }
}
