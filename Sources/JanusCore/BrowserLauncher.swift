import AppKit
import Foundation

public struct LaunchPlan: Equatable, Sendable {
    public let bundleIdentifier: String
    public let arguments: [String]
    public let url: URL

    public init(bundleIdentifier: String, arguments: [String], url: URL) {
        self.bundleIdentifier = bundleIdentifier
        self.arguments = arguments
        self.url = url
    }
}

public enum BrowserLaunchError: LocalizedError, Sendable {
    case applicationNotFound(bundleIdentifier: String)
    case executableMissing(appURL: URL)
    case processLaunchFailed(String)

    public var errorDescription: String? {
        switch self {
        case let .applicationNotFound(bundleID):
            "Could not find installed application for \(bundleID)."
        case let .executableMissing(appURL):
            "Could not locate executable inside \(appURL.path)."
        case let .processLaunchFailed(message):
            "Failed to launch browser: \(message)"
        }
    }
}

public struct BrowserLauncher: Sendable {
    public init() {}

    public func makeLaunchPlan(
        url: URL,
        target: RouteTarget,
        incognito: Bool
    ) -> LaunchPlan {
        switch target {
        case let .chromeProfile(channel, directoryName):
            var args = ["--profile-directory=\(directoryName)"]
            if incognito {
                args.append("--incognito")
            }
            args.append(url.absoluteString)
            return LaunchPlan(
                bundleIdentifier: channel.bundleIdentifier,
                arguments: args,
                url: url
            )

        case let .browser(bundleIdentifier):
            var args: [String] = []
            if incognito {
                if let flag = incognitoFlag(for: bundleIdentifier) {
                    args.append(flag)
                }
            }
            args.append(url.absoluteString)
            return LaunchPlan(
                bundleIdentifier: bundleIdentifier,
                arguments: args,
                url: url
            )
        }
    }

    @MainActor
    public func launch(
        url: URL,
        target: RouteTarget,
        incognito: Bool = false
    ) throws {
        let plan = makeLaunchPlan(url: url, target: target, incognito: incognito)

        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: plan.bundleIdentifier) else {
            throw BrowserLaunchError.applicationNotFound(bundleIdentifier: plan.bundleIdentifier)
        }

        switch target {
        case .chromeProfile:
            try launchChromium(appURL: appURL, plan: plan)

        case .browser:
            if incognito, incognitoFlag(for: plan.bundleIdentifier) != nil {
                try launchChromium(appURL: appURL, plan: plan)
            } else {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config)
            }
        }
    }

    @MainActor
    private func launchChromium(appURL: URL, plan: LaunchPlan) throws {
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: plan.bundleIdentifier)

        if let runningApp = runningApps.first {
            // Chrome is already running: invoking its binary directly hands off
            // --profile-directory and the URL to Chrome's ProcessSingleton with
            // zero duplicate Dock icon bounce.
            guard let executableURL = Bundle(url: appURL)?.executableURL else {
                throw BrowserLaunchError.executableMissing(appURL: appURL)
            }

            let process = Process()
            process.executableURL = executableURL
            process.arguments = plan.arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()
            } catch {
                throw BrowserLaunchError.processLaunchFailed(error.localizedDescription)
            }

            runningApp.activate()
        } else {
            // Chrome is not running: let LaunchServices start it cleanly as a
            // top-level app with our profile arguments.
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.arguments = plan.arguments
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        }
    }

    private func incognitoFlag(for bundleIdentifier: String) -> String? {
        switch bundleIdentifier {
        case "com.google.Chrome",
             "com.google.Chrome.beta",
             "com.google.Chrome.dev",
             "com.google.Chrome.canary",
             "com.brave.Browser",
             "com.vivaldi.Vivaldi":
            return "--incognito"
        case "com.microsoft.edgemac":
            return "--inprivate"
        case "org.mozilla.firefox",
             "app.zen-browser.zen":
            return "-private-window"
        default:
            return nil
        }
    }
}
