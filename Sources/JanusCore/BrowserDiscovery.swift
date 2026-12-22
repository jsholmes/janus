import AppKit
import Foundation

public struct BrowserDiscovery: Sendable {
    public init() {}

    private static let excludedBundleIDs: Set<String> = [
        "com.jsholmes.Janus",
        ChromeChannel.stable.bundleIdentifier,
        ChromeChannel.beta.bundleIdentifier,
        ChromeChannel.dev.bundleIdentifier,
        ChromeChannel.canary.bundleIdentifier,
    ]

    private static let preferredOrder: [String] = [
        "com.apple.Safari",
        "company.thebrowser.Browser", // Arc
        "org.mozilla.firefox",
        "app.zen-browser.zen",
        "com.brave.Browser",
        "com.microsoft.edgemac",
        "com.vivaldi.Vivaldi",
        "com.kagi.kagimacOS", // Orion
        "com.operasoftware.Opera",
    ]

    public func discoverOtherBrowsers(ownBundleID: String? = Bundle.main.bundleIdentifier) -> [ExternalBrowser] {
        guard let probeURL = URL(string: "https://example.com") else { return [] }
        let appURLs = NSWorkspace.shared.urlsForApplications(toOpen: probeURL)

        var seen = Set<String>()
        var browsers: [ExternalBrowser] = []

        for appURL in appURLs {
            guard let bundle = Bundle(url: appURL),
                  let bundleID = bundle.bundleIdentifier,
                  !Self.excludedBundleIDs.contains(bundleID),
                  bundleID != ownBundleID,
                  !seen.contains(bundleID)
            else {
                continue
            }
            seen.insert(bundleID)

            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? appURL.deletingPathExtension().lastPathComponent

            browsers.append(
                ExternalBrowser(
                    bundleIdentifier: bundleID,
                    name: name,
                    appPath: appURL.path
                )
            )
        }

        let rankMap = Dictionary(uniqueKeysWithValues: Self.preferredOrder.enumerated().map { ($1, $0) })
        return browsers.sorted { lhs, rhs in
            let lr = rankMap[lhs.bundleIdentifier] ?? Int.max
            let rr = rankMap[rhs.bundleIdentifier] ?? Int.max
            if lr != rr { return lr < rr }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}
