import AppKit
import Carbon.HIToolbox
import JanusCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settingsStore = SettingsStore()
    private let profileDiscovery = ChromeProfileDiscovery()
    private let browserDiscovery = BrowserDiscovery()
    private let urlCleaner = URLCleaner()
    private let ruleEngine = RuleEngine()
    private let launcher = BrowserLauncher()
    private let pickerController = PickerPanelController()
    private let settingsWindowController = SettingsWindowController()

    private var menuBarController: MenuBarController?
    private var temporaryOverride: TemporaryOverride?
    private var overrideExpiryTimer: Timer?
    private var receivedURLOnLaunch = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Register before launch completes so cold-start clicked links arrive here.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        menuBarController = MenuBarController(
            isDefaultBrowser: { [weak self] in
                self?.isJanusDefaultBrowser() ?? false
            },
            setAsDefaultBrowser: { [weak self] in
                self?.setJanusAsDefaultBrowser()
            },
            getProfiles: { [weak self] in
                self?.discoverVisibleProfiles() ?? []
            },
            getTemporaryOverride: { [weak self] in
                self?.activeTemporaryOverride()
            },
            setTemporaryOverride: { [weak self] override in
                self?.updateTemporaryOverride(override)
            },
            onPreviewPicker: { [weak self] in
                self?.previewPicker()
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        // CLI test helpers: `Janus --preview` or `Janus --open https://example.com`
        let args = CommandLine.arguments
        if args.contains("--preview") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.previewPicker()
            }
            return
        }
        if let openIdx = args.firstIndex(of: "--open"), openIdx + 1 < args.count,
           let url = URL(string: args[openIdx + 1])
        {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.handleIncomingURL(url, sourceApp: nil, forcePrompt: false)
            }
            return
        }

        // On first direct launch (not triggered by a clicked link), open Settings
        // if Janus isn't yet registered as the default browser.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            if !self.receivedURLOnLaunch && !self.isJanusDefaultBrowser() {
                self.openSettings()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    @objc private func handleGetURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        receivedURLOnLaunch = true

        guard let urlString = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: urlString)
        else {
            return
        }

        let sourceApp = resolveSourceApp(from: event)
        let forcePrompt = NSEvent.modifierFlags.contains(.option)

        handleIncomingURL(url, sourceApp: sourceApp, forcePrompt: forcePrompt)
    }

    private func resolveSourceApp(from event: NSAppleEventDescriptor) -> SourceAppInfo? {
        let ownBundleID = Bundle.main.bundleIdentifier

        if let pidDesc = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr)) {
            let pid = pidDesc.int32Value
            if pid > 0, let app = NSRunningApplication(processIdentifier: pid),
               let bundleID = app.bundleIdentifier,
               bundleID != ownBundleID,
               bundleID != "com.apple.dock",
               bundleID != "com.apple.LaunchServices.OpenWith"
            {
                return SourceAppInfo(
                    bundleIdentifier: bundleID,
                    name: app.localizedName ?? bundleID
                )
            }
        }

        if let front = NSWorkspace.shared.frontmostApplication,
           let bundleID = front.bundleIdentifier,
           bundleID != ownBundleID
        {
            return SourceAppInfo(
                bundleIdentifier: bundleID,
                name: front.localizedName ?? bundleID
            )
        }

        return nil
    }

    private func handleIncomingURL(_ url: URL, sourceApp: SourceAppInfo?, forcePrompt: Bool) {
        let settings = settingsStore.settings
        let cleanResult = settings.stripTrackingParameters
            ? urlCleaner.clean(url)
            : URLCleanResult(url: url, removedParameters: [])

        let link = IncomingLink(
            originalURL: url,
            cleanedURL: cleanResult.url,
            removedTrackingParams: cleanResult.removedParameters,
            sourceApp: sourceApp,
            forcePrompt: forcePrompt
        )

        let overrideTarget = activeTemporaryOverride()?.target
        let decision = ruleEngine.decide(
            url: link.effectiveURL,
            sourceAppBundleID: sourceApp?.bundleIdentifier,
            settings: settings,
            forcePrompt: forcePrompt,
            temporaryOverride: overrideTarget
        )

        switch decision {
        case let .open(target, incognito, _):
            launchTarget(target, url: link.effectiveURL, incognito: incognito)

        case .prompt:
            showPicker(for: link)
        }
    }

    private func showPicker(for link: IncomingLink) {
        let profiles = discoverVisibleProfiles()
        let otherBrowsers = settingsStore.settings.showOtherBrowsers
            ? browserDiscovery.discoverOtherBrowsers()
            : []

        pickerController.show(
            link: link,
            profiles: profiles,
            otherBrowsers: otherBrowsers,
            placement: settingsStore.settings.pickerPlacement,
            onSelect: { [weak self] action in
                guard let self else { return }
                if action.saveDomainRule {
                    self.settingsStore.addDomainRule(
                        for: link.effectiveURL,
                        target: action.target,
                        incognito: action.incognito
                    )
                }
                self.launchTarget(action.target, url: link.effectiveURL, incognito: action.incognito)
            },
            onCopyURL: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link.effectiveURL.absoluteString, forType: .string)
            }
        )
    }

    private func launchTarget(_ target: RouteTarget, url: URL, incognito: Bool) {
        do {
            try launcher.launch(url: url, target: target, incognito: incognito)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Janus could not open link"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func discoverChannels() -> [ChromeChannel] {
        settingsStore.settings.includeOtherChromeChannels
            ? ChromeChannel.allCases
            : [.stable]
    }

    private func discoverVisibleProfiles() -> [ChromeProfile] {
        profileDiscovery.discoverProfiles(
            channels: discoverChannels(),
            preferredOrder: settingsStore.settings.profileOrder,
            hiddenProfileIDs: Set(settingsStore.settings.hiddenProfileIDs),
            includeHidden: false
        )
    }

    private func discoverAllProfiles() -> [ChromeProfile] {
        profileDiscovery.discoverProfiles(
            channels: discoverChannels(),
            preferredOrder: settingsStore.settings.profileOrder,
            hiddenProfileIDs: Set(settingsStore.settings.hiddenProfileIDs),
            includeHidden: true
        )
    }

    private func activeTemporaryOverride() -> TemporaryOverride? {
        guard let current = temporaryOverride else { return nil }
        if let expiresAt = current.expiresAt, expiresAt <= Date() {
            updateTemporaryOverride(nil)
            return nil
        }
        return current
    }

    private func updateTemporaryOverride(_ override: TemporaryOverride?) {
        overrideExpiryTimer?.invalidate()
        overrideExpiryTimer = nil
        temporaryOverride = override
        menuBarController?.updateIconAppearance(hasActiveOverride: override != nil)

        if let expiresAt = override?.expiresAt {
            let interval = max(1, expiresAt.timeIntervalSinceNow)
            overrideExpiryTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updateTemporaryOverride(nil)
                }
            }
        }
    }

    private func isJanusDefaultBrowser() -> Bool {
        guard let probe = URL(string: "https://example.com"),
              let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
              let handlerID = Bundle(url: appURL)?.bundleIdentifier,
              let ownID = Bundle.main.bundleIdentifier
        else {
            return false
        }
        return handlerID == ownID
    }

    private func setJanusAsDefaultBrowser() {
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else {
            let alert = NSAlert()
            alert.messageText = "Run Janus from Janus.app"
            alert.informativeText = "Build and install Janus.app via ./scripts/install.sh to register Janus as your default browser."
            alert.runModal()
            return
        }

        NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http") { _ in }
        NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "https") { _ in }
    }

    private func previewPicker() {
        let sample = URL(string: "https://github.com/jsholmes/janus?utm_source=preview&utm_medium=demo")!
        let cleanResult = settingsStore.settings.stripTrackingParameters
            ? urlCleaner.clean(sample)
            : URLCleanResult(url: sample, removedParameters: [])

        let link = IncomingLink(
            originalURL: sample,
            cleanedURL: cleanResult.url,
            removedTrackingParams: cleanResult.removedParameters,
            sourceApp: SourceAppInfo(bundleIdentifier: "com.jsholmes.Janus", name: "Preview"),
            forcePrompt: true
        )
        showPicker(for: link)
    }

    private func openSettings() {
        settingsWindowController.show(
            settingsStore: settingsStore,
            refreshProfiles: { [weak self] in
                self?.discoverAllProfiles() ?? []
            },
            refreshOtherBrowsers: { [weak self] in
                self?.browserDiscovery.discoverOtherBrowsers() ?? []
            },
            isDefaultBrowser: { [weak self] in
                self?.isJanusDefaultBrowser() ?? false
            },
            setAsDefaultBrowser: { [weak self] in
                self?.setJanusAsDefaultBrowser()
            },
            previewPicker: { [weak self] in
                self?.previewPicker()
            }
        )
    }
}
