import Foundation

public enum ChromeChannel: String, Codable, CaseIterable, Sendable, Hashable {
    case stable
    case beta
    case dev
    case canary

    public var displayName: String {
        switch self {
        case .stable: "Google Chrome"
        case .beta: "Google Chrome Beta"
        case .dev: "Google Chrome Dev"
        case .canary: "Google Chrome Canary"
        }
    }

    public var shortLabel: String? {
        switch self {
        case .stable: nil
        case .beta: "Beta"
        case .dev: "Dev"
        case .canary: "Canary"
        }
    }

    public var bundleIdentifier: String {
        switch self {
        case .stable: "com.google.Chrome"
        case .beta: "com.google.Chrome.beta"
        case .dev: "com.google.Chrome.dev"
        case .canary: "com.google.Chrome.canary"
        }
    }

    public var dataDirectoryRelativePath: String {
        switch self {
        case .stable: "Google/Chrome"
        case .beta: "Google/Chrome Beta"
        case .dev: "Google/Chrome Dev"
        case .canary: "Google/Chrome Canary"
        }
    }
}

public struct RGBColor: Codable, Equatable, Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Chrome stores profile highlight/fill colors as signed 32-bit ARGB integers.
    public init(signedChromeARGB value: Int64) {
        let argb = UInt32(bitPattern: Int32(truncatingIfNeeded: value))
        self.red = Double((argb >> 16) & 0xFF) / 255.0
        self.green = Double((argb >> 8) & 0xFF) / 255.0
        self.blue = Double(argb & 0xFF) / 255.0
    }
}

public struct ChromeProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let channel: ChromeChannel
    public let directoryName: String
    public let displayName: String
    public let email: String?
    public let gaiaName: String?
    public let avatarPath: String?
    public let accentColor: RGBColor?
    public let isLastUsed: Bool
    public let activeTime: Double?

    public var id: String {
        "\(channel.rawValue)::\(directoryName)"
    }

    public init(
        channel: ChromeChannel = .stable,
        directoryName: String,
        displayName: String,
        email: String? = nil,
        gaiaName: String? = nil,
        avatarPath: String? = nil,
        accentColor: RGBColor? = nil,
        isLastUsed: Bool = false,
        activeTime: Double? = nil
    ) {
        self.channel = channel
        self.directoryName = directoryName
        self.displayName = displayName
        self.email = email
        self.gaiaName = gaiaName
        self.avatarPath = avatarPath
        self.accentColor = accentColor
        self.isLastUsed = isLastUsed
        self.activeTime = activeTime
    }

    public var subtitle: String? {
        if let email, !email.isEmpty {
            return email
        }
        if let gaiaName, !gaiaName.isEmpty, gaiaName.caseInsensitiveCompare(displayName) != .orderedSame {
            return gaiaName
        }
        return directoryName == "Default" ? nil : directoryName
    }

    public var initials: String {
        let words = displayName
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(2)
        let chars = words.compactMap { $0.first }.map { String($0).uppercased() }
        return chars.isEmpty ? "C" : chars.joined()
    }
}

public struct ExternalBrowser: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let bundleIdentifier: String
    public let name: String
    public let appPath: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String, appPath: String) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.appPath = appPath
    }
}

public enum RouteTarget: Codable, Equatable, Hashable, Sendable {
    case chromeProfile(channel: ChromeChannel, directoryName: String)
    case browser(bundleIdentifier: String)

    public var stableKey: String {
        switch self {
        case let .chromeProfile(channel, directoryName):
            return "chrome::\(channel.rawValue)::\(directoryName)"
        case let .browser(bundleIdentifier):
            return "browser::\(bundleIdentifier)"
        }
    }
}

public struct RoutingRule: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlPattern: String
    public var sourceAppBundleID: String?
    public var target: RouteTarget
    public var openInIncognito: Bool
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String = "",
        urlPattern: String = "",
        sourceAppBundleID: String? = nil,
        target: RouteTarget,
        openInIncognito: Bool = false,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.urlPattern = urlPattern
        self.sourceAppBundleID = sourceAppBundleID
        self.target = target
        self.openInIncognito = openInIncognito
        self.isEnabled = isEnabled
    }

    public var displayTitle: String {
        if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if !urlPattern.isEmpty, let sourceAppBundleID, !sourceAppBundleID.isEmpty {
            return "\(urlPattern) (from \(sourceAppBundleID))"
        }
        if !urlPattern.isEmpty {
            return urlPattern
        }
        if let sourceAppBundleID, !sourceAppBundleID.isEmpty {
            return "From \(sourceAppBundleID)"
        }
        return "Untitled Rule"
    }
}

public enum PickerPlacement: String, Codable, CaseIterable, Sendable {
    case nearCursor
    case activeScreenCenter

    public var title: String {
        switch self {
        case .nearCursor: "Near cursor"
        case .activeScreenCenter: "Center of active screen"
        }
    }
}

public enum RoutingBehavior: String, Codable, CaseIterable, Sendable {
    case rulesThenAsk
    case alwaysAsk
    case defaultUnlessModifier

    public var title: String {
        switch self {
        case .rulesThenAsk: "Use rules, otherwise ask"
        case .alwaysAsk: "Always ask"
        case .defaultUnlessModifier: "Use default profile (hold Option to ask)"
        }
    }
}

public struct JanusSettings: Codable, Equatable, Sendable {
    public var routingBehavior: RoutingBehavior
    public var pickerPlacement: PickerPlacement
    public var stripTrackingParameters: Bool
    public var showOtherBrowsers: Bool
    public var includeOtherChromeChannels: Bool
    public var defaultTarget: RouteTarget?
    public var profileOrder: [String]
    public var hiddenProfileIDs: [String]
    public var rules: [RoutingRule]

    public init(
        routingBehavior: RoutingBehavior = .rulesThenAsk,
        pickerPlacement: PickerPlacement = .nearCursor,
        stripTrackingParameters: Bool = true,
        showOtherBrowsers: Bool = false,
        includeOtherChromeChannels: Bool = false,
        defaultTarget: RouteTarget? = nil,
        profileOrder: [String] = [],
        hiddenProfileIDs: [String] = [],
        rules: [RoutingRule] = []
    ) {
        self.routingBehavior = routingBehavior
        self.pickerPlacement = pickerPlacement
        self.stripTrackingParameters = stripTrackingParameters
        self.showOtherBrowsers = showOtherBrowsers
        self.includeOtherChromeChannels = includeOtherChromeChannels
        self.defaultTarget = defaultTarget
        self.profileOrder = profileOrder
        self.hiddenProfileIDs = hiddenProfileIDs
        self.rules = rules
    }
}

public struct SourceAppInfo: Equatable, Hashable, Sendable {
    public let bundleIdentifier: String
    public let name: String

    public init(bundleIdentifier: String, name: String) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
    }
}

public struct IncomingLink: Equatable, Sendable {
    public let originalURL: URL
    public let cleanedURL: URL
    public let removedTrackingParams: [String]
    public let sourceApp: SourceAppInfo?
    public let forcePrompt: Bool

    public init(
        originalURL: URL,
        cleanedURL: URL,
        removedTrackingParams: [String] = [],
        sourceApp: SourceAppInfo? = nil,
        forcePrompt: Bool = false
    ) {
        self.originalURL = originalURL
        self.cleanedURL = cleanedURL
        self.removedTrackingParams = removedTrackingParams
        self.sourceApp = sourceApp
        self.forcePrompt = forcePrompt
    }

    public var effectiveURL: URL { cleanedURL }
}
