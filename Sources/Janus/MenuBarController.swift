import AppKit
import JanusCore
import ServiceManagement

struct TemporaryOverride: Equatable {
    let target: RouteTarget
    let label: String
    let expiresAt: Date?
}

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu: NSMenu

    private let isDefaultBrowser: () -> Bool
    private let setAsDefaultBrowser: () -> Void
    private let getProfiles: () -> [ChromeProfile]
    private let getTemporaryOverride: () -> TemporaryOverride?
    private let setTemporaryOverride: (TemporaryOverride?) -> Void
    private let onPreviewPicker: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    init(
        isDefaultBrowser: @escaping () -> Bool,
        setAsDefaultBrowser: @escaping () -> Void,
        getProfiles: @escaping () -> [ChromeProfile],
        getTemporaryOverride: @escaping () -> TemporaryOverride?,
        setTemporaryOverride: @escaping (TemporaryOverride?) -> Void,
        onPreviewPicker: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()
        self.isDefaultBrowser = isDefaultBrowser
        self.setAsDefaultBrowser = setAsDefaultBrowser
        self.getProfiles = getProfiles
        self.getTemporaryOverride = getTemporaryOverride
        self.setTemporaryOverride = setTemporaryOverride
        self.onPreviewPicker = onPreviewPicker
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit

        super.init()

        if let button = statusItem.button {
            button.image = JanusBranding.menuBarImage()
            button.toolTip = "Janus — Chrome Profile Gateway"
        }

        menu.delegate = self
        statusItem.menu = menu
    }

    func updateIconAppearance(hasActiveOverride: Bool) {
        guard let button = statusItem.button else { return }
        button.appearsDisabled = hasActiveOverride
        if hasActiveOverride, let override = getTemporaryOverride() {
            button.toolTip = "Janus — Routing all links to \(override.label)"
        } else {
            button.toolTip = "Janus — Chrome Profile Gateway"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        // Default browser status
        if isDefaultBrowser() {
            let status = NSMenuItem(title: "✓ Janus is your default browser", action: nil, keyEquivalent: "")
            status.isEnabled = false
            menu.addItem(status)
        } else {
            let setDefault = NSMenuItem(
                title: "Set Janus as Default Browser…",
                action: #selector(handleSetDefault),
                keyEquivalent: ""
            )
            setDefault.target = self
            menu.addItem(setDefault)
        }

        menu.addItem(.separator())

        // Active temporary override indicator
        if let active = getTemporaryOverride() {
            let suffix: String
            if let expiresAt = active.expiresAt {
                let mins = max(1, Int(ceil(expiresAt.timeIntervalSinceNow / 60)))
                suffix = " (\(mins)m left)"
            } else {
                suffix = ""
            }

            let infoItem = NSMenuItem(
                title: "Routing all links → \(active.label)\(suffix)",
                action: nil,
                keyEquivalent: ""
            )
            infoItem.isEnabled = false
            menu.addItem(infoItem)

            let clearItem = NSMenuItem(
                title: "Resume Asking on Click",
                action: #selector(handleClearOverride),
                keyEquivalent: ""
            )
            clearItem.target = self
            menu.addItem(clearItem)
            menu.addItem(.separator())
        }

        // Quick Route Override submenu
        let profiles = getProfiles()
        let quickRouteItem = NSMenuItem(title: "Temporarily Route All Links To", action: nil, keyEquivalent: "")
        let quickRouteSubmenu = NSMenu()

        if profiles.isEmpty {
            let noneItem = NSMenuItem(title: "No Chrome profiles detected", action: nil, keyEquivalent: "")
            noneItem.isEnabled = false
            quickRouteSubmenu.addItem(noneItem)
        } else {
            for profile in profiles {
                let profileItem = NSMenuItem(title: profile.displayName, action: nil, keyEquivalent: "")
                let durationMenu = NSMenu()

                let durations: [(String, TimeInterval?)] = [
                    ("For 15 minutes", 15 * 60),
                    ("For 1 hour", 60 * 60),
                    ("Until turned off", nil),
                ]
                for (title, interval) in durations {
                    let item = NSMenuItem(
                        title: title,
                        action: #selector(handleQuickRouteSelection(_:)),
                        keyEquivalent: ""
                    )
                    item.target = self
                    item.representedObject = QuickRoutePayload(
                        target: .chromeProfile(channel: profile.channel, directoryName: profile.directoryName),
                        label: profile.displayName,
                        duration: interval
                    )
                    durationMenu.addItem(item)
                }

                profileItem.submenu = durationMenu
                quickRouteSubmenu.addItem(profileItem)
            }
        }
        quickRouteItem.submenu = quickRouteSubmenu
        menu.addItem(quickRouteItem)

        // Preview picker
        let previewItem = NSMenuItem(
            title: "Preview Picker…",
            action: #selector(handlePreview),
            keyEquivalent: "p"
        )
        previewItem.target = self
        menu.addItem(previewItem)

        menu.addItem(.separator())

        // Settings
        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        // Launch at Login
        let launchItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(handleToggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchItem.target = self
        launchItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Janus",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func handleSetDefault() {
        setAsDefaultBrowser()
    }

    @objc private func handleClearOverride() {
        setTemporaryOverride(nil)
    }

    @objc private func handleQuickRouteSelection(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? QuickRoutePayload else { return }
        let expiresAt = payload.duration.map { Date().addingTimeInterval($0) }
        setTemporaryOverride(
            TemporaryOverride(
                target: payload.target,
                label: payload.label,
                expiresAt: expiresAt
            )
        )
    }

    @objc private func handlePreview() {
        onPreviewPicker()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleToggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not update Launch at Login"
            alert.informativeText = "Make sure Janus.app is installed in /Applications.\n\n\(error.localizedDescription)"
            alert.runModal()
        }
    }

    @objc private func handleQuit() {
        onQuit()
    }
}

private final class QuickRoutePayload: NSObject {
    let target: RouteTarget
    let label: String
    let duration: TimeInterval?

    init(target: RouteTarget, label: String, duration: TimeInterval?) {
        self.target = target
        self.label = label
        self.duration = duration
    }
}
