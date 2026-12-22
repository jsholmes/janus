import Foundation

public struct URLCleanResult: Equatable, Sendable {
    public let url: URL
    public let removedParameters: [String]

    public init(url: URL, removedParameters: [String]) {
        self.url = url
        self.removedParameters = removedParameters
    }
}

public struct URLCleaner: Sendable {
    private static let exactTrackingKeys: Set<String> = [
        "fbclid",
        "gclid",
        "gclsrc",
        "dclid",
        "gbraid",
        "wbraid",
        "msclkid",
        "twclid",
        "ttclid",
        "yclid",
        "igshid",
        "igsh",
        "mc_cid",
        "mc_eid",
        "mkt_tok",
        "oly_anon_id",
        "oly_enc_id",
        "vero_id",
        "vero_conv",
        "ref_src",
        "ref_url",
        "_hsenc",
        "_hsmi",
        "hsctatracking",
        "s_cid",
        "wickedid",
        "spm",
    ]

    private static let trackingPrefixes: [String] = [
        "utm_",
        "hsa_",
        "mtm_",
        "pk_",
    ]

    public init() {}

    public func clean(_ url: URL) -> URLCleanResult {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let queryItems = components.queryItems,
              !queryItems.isEmpty
        else {
            return URLCleanResult(url: url, removedParameters: [])
        }

        let host = components.host?.lowercased() ?? ""
        var kept: [URLQueryItem] = []
        var removed: [String] = []

        for item in queryItems {
            let lower = item.name.lowercased()
            if shouldStrip(key: lower, host: host) {
                removed.append(item.name)
            } else {
                kept.append(item)
            }
        }

        guard !removed.isEmpty else {
            return URLCleanResult(url: url, removedParameters: [])
        }

        components.queryItems = kept.isEmpty ? nil : kept
        return URLCleanResult(
            url: components.url ?? url,
            removedParameters: removed
        )
    }

    private func shouldStrip(key: String, host: String) -> Bool {
        if Self.exactTrackingKeys.contains(key) {
            return true
        }
        if Self.trackingPrefixes.contains(where: { key.hasPrefix($0) }) {
            return true
        }
        // YouTube / Spotify / X share-tracking params
        if key == "si", (host.contains("youtu.be") || host.contains("youtube.com") || host.contains("spotify.com")) {
            return true
        }
        if key == "feature", (host.contains("youtube.com") || host.contains("youtu.be")) {
            return true
        }
        if (key == "s" || key == "t"), (host == "x.com" || host == "twitter.com" || host.hasSuffix(".x.com") || host.hasSuffix(".twitter.com")) {
            return true
        }
        return false
    }
}
