import Foundation

public enum RoutingDecision: Equatable, Sendable {
    case open(target: RouteTarget, incognito: Bool, matchedRule: RoutingRule?)
    case prompt
}

public struct RuleEngine: Sendable {
    public init() {}

    public func decide(
        url: URL,
        sourceAppBundleID: String?,
        settings: JanusSettings,
        forcePrompt: Bool = false,
        temporaryOverride: RouteTarget? = nil
    ) -> RoutingDecision {
        if forcePrompt {
            return .prompt
        }

        if let temporaryOverride {
            return .open(target: temporaryOverride, incognito: false, matchedRule: nil)
        }

        switch settings.routingBehavior {
        case .alwaysAsk:
            return .prompt

        case .rulesThenAsk:
            if let rule = firstMatchingRule(url: url, sourceAppBundleID: sourceAppBundleID, rules: settings.rules) {
                return .open(target: rule.target, incognito: rule.openInIncognito, matchedRule: rule)
            }
            return .prompt

        case .defaultUnlessModifier:
            if let rule = firstMatchingRule(url: url, sourceAppBundleID: sourceAppBundleID, rules: settings.rules) {
                return .open(target: rule.target, incognito: rule.openInIncognito, matchedRule: rule)
            }
            if let defaultTarget = settings.defaultTarget {
                return .open(target: defaultTarget, incognito: false, matchedRule: nil)
            }
            return .prompt
        }
    }

    public func firstMatchingRule(
        url: URL,
        sourceAppBundleID: String?,
        rules: [RoutingRule]
    ) -> RoutingRule? {
        rules.first { rule in
            rule.isEnabled && matches(rule: rule, url: url, sourceAppBundleID: sourceAppBundleID)
        }
    }

    public func matches(
        rule: RoutingRule,
        url: URL,
        sourceAppBundleID: String?
    ) -> Bool {
        let trimmedPattern = rule.urlPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSource = rule.sourceAppBundleID?.trimmingCharacters(in: .whitespacesAndNewlines)

        // A rule with neither URL pattern nor source app should never match blindly.
        if trimmedPattern.isEmpty && (trimmedSource?.isEmpty ?? true) {
            return false
        }

        if let trimmedSource, !trimmedSource.isEmpty {
            guard let sourceAppBundleID,
                  sourceAppBundleID.caseInsensitiveCompare(trimmedSource) == .orderedSame
            else {
                return false
            }
        }

        if !trimmedPattern.isEmpty {
            return matchesURLPattern(trimmedPattern, url: url)
        }

        return true
    }

    public func matchesURLPattern(_ rawPattern: String, url: URL) -> Bool {
        let pattern = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pattern.isEmpty else { return false }

        // Regex syntax: /pattern/
        if pattern.count >= 2, pattern.hasPrefix("/"), pattern.hasSuffix("/") {
            let regexBody = String(pattern.dropFirst().dropLast())
            guard let regex = try? NSRegularExpression(pattern: regexBody, options: [.caseInsensitive]) else {
                return false
            }
            let full = url.absoluteString
            let range = NSRange(full.startIndex..<full.endIndex, in: full)
            return regex.firstMatch(in: full, options: [], range: range) != nil
        }

        let host = (url.host ?? "").lowercased()
        let normalizedHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let hostAndPath = host + (url.path.isEmpty ? "" : url.path)
        let fullWithoutScheme = stripScheme(url.absoluteString).lowercased()

        // Strip optional http(s):// from user pattern for convenience
        let cleanedPattern = stripScheme(pattern).lowercased()

        // Pattern includes a path component (e.g. github.com/myorg/*)
        if cleanedPattern.contains("/") {
            if cleanedPattern.contains("*") {
                return wildcardMatch(pattern: cleanedPattern, text: fullWithoutScheme)
                    || wildcardMatch(pattern: cleanedPattern, text: hostAndPath.lowercased())
            } else {
                let normalizedTarget = hostAndPath.lowercased()
                return normalizedTarget == cleanedPattern
                    || normalizedTarget.hasPrefix(cleanedPattern.hasSuffix("/") ? cleanedPattern : cleanedPattern + "/")
            }
        }

        // Host-only pattern
        if cleanedPattern.hasPrefix("*.") {
            let suffix = String(cleanedPattern.dropFirst(2))
            return host == suffix || host.hasSuffix("." + suffix)
        }

        if cleanedPattern.contains("*") {
            return wildcardMatch(pattern: cleanedPattern, text: host)
        }

        // Bare domain like "github.com" matches "github.com", "www.github.com", and subdomains like "gist.github.com"
        return host == cleanedPattern
            || normalizedHost == cleanedPattern
            || host.hasSuffix("." + cleanedPattern)
    }

    private func stripScheme(_ text: String) -> String {
        if let range = text.range(of: "://") {
            return String(text[range.upperBound...])
        }
        return text
    }

    private func wildcardMatch(pattern: String, text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: pattern)
        let regexPattern = "^" + escaped.replacingOccurrences(of: "\\*", with: ".*") + "$"
        guard let regex = try? NSRegularExpression(pattern: regexPattern, options: [.caseInsensitive]) else {
            return false
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}
