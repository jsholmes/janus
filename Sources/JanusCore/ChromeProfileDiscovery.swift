import Foundation

public struct ChromeProfileDiscovery: Sendable {
    private let applicationSupportURL: URL

    public init(applicationSupportURL: URL = ChromeProfileDiscovery.defaultApplicationSupportURL) {
        self.applicationSupportURL = applicationSupportURL
    }

    public static var defaultApplicationSupportURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    }

    public func discoverProfiles(
        channels: [ChromeChannel] = [.stable],
        preferredOrder: [String] = [],
        hiddenProfileIDs: Set<String> = [],
        includeHidden: Bool = false
    ) -> [ChromeProfile] {
        var discovered: [ChromeProfile] = []

        for channel in channels {
            let channelDir = applicationSupportURL.appendingPathComponent(channel.dataDirectoryRelativePath, isDirectory: true)
            let localStateURL = channelDir.appendingPathComponent("Local State")
            guard let data = try? Data(contentsOf: localStateURL) else {
                continue
            }
            let profiles = parseLocalState(
                data: data,
                channel: channel,
                channelDirectoryURL: channelDir,
                verifyDirectoriesExist: true
            )
            discovered.append(contentsOf: profiles)
        }

        let filtered = includeHidden
            ? discovered
            : discovered.filter { !hiddenProfileIDs.contains($0.id) }

        return sortProfiles(filtered, preferredOrder: preferredOrder)
    }

    public func parseLocalState(
        data: Data,
        channel: ChromeChannel = .stable,
        channelDirectoryURL: URL? = nil,
        verifyDirectoriesExist: Bool = false
    ) -> [ChromeProfile] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profileSection = root["profile"] as? [String: Any],
              let infoCache = profileSection["info_cache"] as? [String: Any]
        else {
            return []
        }

        let lastUsed = profileSection["last_used"] as? String
        let fm = FileManager.default
        var results: [ChromeProfile] = []

        for (directoryName, rawEntry) in infoCache {
            guard let entry = rawEntry as? [String: Any] else { continue }

            // Skip temporary Guest/System/omitted profiles
            if (entry["is_ephemeral"] as? Bool) == true { continue }
            if (entry["is_omitted_from_profile_list"] as? Bool) == true { continue }
            if directoryName == "System Profile" || directoryName == "Guest Profile" { continue }

            let profileDirURL = channelDirectoryURL?.appendingPathComponent(directoryName, isDirectory: true)
            if verifyDirectoriesExist, let profileDirURL, !fm.fileExists(atPath: profileDirURL.path) {
                continue
            }

            let rawName = (entry["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let gaiaName = (entry["gaia_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let userName = (entry["user_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

            let displayName: String
            if let rawName, !rawName.isEmpty {
                displayName = rawName
            } else if let gaiaName, !gaiaName.isEmpty {
                displayName = gaiaName
            } else if let userName, !userName.isEmpty {
                displayName = userName
            } else {
                displayName = directoryName
            }

            var avatarPath: String?
            if let profileDirURL {
                let candidateNames = [
                    entry["gaia_picture_file_name"] as? String,
                    "Google Profile Picture.png",
                ].compactMap { $0 }.filter { !$0.isEmpty }

                for fileName in candidateNames {
                    let candidateURL = profileDirURL.appendingPathComponent(fileName)
                    if fm.fileExists(atPath: candidateURL.path) {
                        avatarPath = candidateURL.path
                        break
                    }
                }
            }

            let accentColor: RGBColor?
            if let colorNum = entry["profile_highlight_color"] as? NSNumber {
                accentColor = RGBColor(signedChromeARGB: colorNum.int64Value)
            } else if let fillNum = entry["default_avatar_fill_color"] as? NSNumber {
                accentColor = RGBColor(signedChromeARGB: fillNum.int64Value)
            } else {
                accentColor = nil
            }

            let activeTime = (entry["active_time"] as? NSNumber)?.doubleValue

            results.append(
                ChromeProfile(
                    channel: channel,
                    directoryName: directoryName,
                    displayName: displayName,
                    email: (userName?.isEmpty == false) ? userName : nil,
                    gaiaName: (gaiaName?.isEmpty == false) ? gaiaName : nil,
                    avatarPath: avatarPath,
                    accentColor: accentColor,
                    isLastUsed: directoryName == lastUsed,
                    activeTime: activeTime
                )
            )
        }

        return sortProfiles(results, preferredOrder: [])
    }

    public func sortProfiles(_ profiles: [ChromeProfile], preferredOrder: [String]) -> [ChromeProfile] {
        let orderIndex = Dictionary(uniqueKeysWithValues: preferredOrder.enumerated().map { ($1, $0) })

        return profiles.sorted { lhs, rhs in
            let leftRank = orderIndex[lhs.id]
            let rightRank = orderIndex[rhs.id]
            switch (leftRank, rightRank) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                if lhs.channel != rhs.channel {
                    return channelRank(lhs.channel) < channelRank(rhs.channel)
                }
                if lhs.isLastUsed != rhs.isLastUsed {
                    return lhs.isLastUsed
                }
                if let lTime = lhs.activeTime, let rTime = rhs.activeTime, lTime != rTime {
                    return lTime > rTime
                }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
        }
    }

    private func channelRank(_ channel: ChromeChannel) -> Int {
        switch channel {
        case .stable: 0
        case .beta: 1
        case .dev: 2
        case .canary: 3
        }
    }
}
