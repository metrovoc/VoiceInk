import Foundation

struct WebsiteTriggerTarget: Equatable, Sendable {
    let host: String
    let port: Int?
    let path: String
}

enum WebsiteTriggerMatcher {
    static func target(fromBrowserURL value: String) -> WebsiteTriggerTarget? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let absolute = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let components = URLComponents(string: absolute),
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        let encodedPath = components.percentEncodedPath
        let decodedPath = encodedPath.removingPercentEncoding ?? components.path
        return WebsiteTriggerTarget(
            host: normalizedHost(host),
            port: components.port,
            path: decodedPath.lowercased()
        )
    }

    static func matches(trigger rawTrigger: String, target: WebsiteTriggerTarget) -> Bool {
        guard let trigger = parsedTrigger(rawTrigger) else { return false }
        guard target.host == trigger.host || target.host.hasSuffix(".\(trigger.host)") else {
            return false
        }
        if let port = trigger.port, target.port != port {
            return false
        }
        guard !trigger.path.isEmpty else { return true }

        let prefix = "/\(trigger.path)"
        return target.path == prefix || target.path.hasPrefix("\(prefix)/")
    }

    private static func parsedTrigger(_ value: String) -> WebsiteTriggerTarget? {
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let schemeRange = trimmed.range(of: "://") {
            trimmed.removeSubrange(trimmed.startIndex..<schemeRange.upperBound)
        }
        if let suffixStart = trimmed.firstIndex(where: { $0 == "?" || $0 == "#" }) {
            trimmed = String(trimmed[..<suffixStart])
        }

        let pieces = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let authority = pieces.first, !authority.isEmpty,
              let parsedAuthority = parsedAuthority(String(authority)) else {
            return nil
        }

        let rawPath = pieces.count == 2 ? String(pieces[1]) : ""
        let decodedPath = (rawPath.removingPercentEncoding ?? rawPath)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()
        return WebsiteTriggerTarget(
            host: parsedAuthority.host,
            port: parsedAuthority.port,
            path: decodedPath
        )
    }

    private static func parsedAuthority(_ authority: String) -> (host: String, port: Int?)? {
        guard !authority.contains("@") else { return nil }

        if authority.hasPrefix("[") {
            guard let closing = authority.firstIndex(of: "]") else { return nil }
            let host = String(authority[authority.index(after: authority.startIndex)..<closing])
            let suffix = authority[authority.index(after: closing)...]
            if suffix.isEmpty {
                return (normalizedHost(host), nil)
            }
            guard suffix.first == ":", let port = validPort(suffix.dropFirst()) else { return nil }
            return (normalizedHost(host), port)
        }

        let colonCount = authority.reduce(into: 0) { count, character in
            if character == ":" { count += 1 }
        }
        guard colonCount <= 1 else {
            return (normalizedHost(authority), nil)
        }
        guard let separator = authority.firstIndex(of: ":") else {
            return (normalizedHost(authority), nil)
        }

        let host = String(authority[..<separator])
        let suffix = authority[authority.index(after: separator)...]
        guard let port = validPort(suffix) else { return nil }
        return (normalizedHost(host), port)
    }

    private static func validPort(_ value: Substring) -> Int? {
        guard let port = Int(value), (1...65_535).contains(port) else { return nil }
        return port
    }

    private static func normalizedHost(_ host: String) -> String {
        let lowercased = host.lowercased()
        return lowercased.hasPrefix("www.") ? String(lowercased.dropFirst(4)) : lowercased
    }
}
