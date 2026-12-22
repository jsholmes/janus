import AppKit
import JanusCore
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(
        settingsStore: SettingsStore,
        refreshProfiles: @escaping () -> [ChromeProfile],
        refreshOtherBrowsers: @escaping () -> [ExternalBrowser],
        isDefaultBrowser: @escaping () -> Bool,
        setAsDefaultBrowser: @escaping () -> Void,
        previewPicker: @escaping () -> Void
    ) {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = SettingsRootView(
            settingsStore: settingsStore,
            refreshProfiles: refreshProfiles,
            refreshOtherBrowsers: refreshOtherBrowsers,
            isDefaultBrowser: isDefaultBrowser,
            setAsDefaultBrowser: setAsDefaultBrowser,
            previewPicker: previewPicker
        )

        let hostingController = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Janus Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 580, height: 450))
        window.center()
        window.delegate = self
        window.isReleasedWhenClosed = false

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

private struct SettingsRootView: View {
    @ObservedObject var settingsStore: SettingsStore
    let refreshProfiles: () -> [ChromeProfile]
    let refreshOtherBrowsers: () -> [ExternalBrowser]
    let isDefaultBrowser: () -> Bool
    let setAsDefaultBrowser: () -> Void
    let previewPicker: () -> Void

    @State private var profiles: [ChromeProfile] = []
    @State private var otherBrowsers: [ExternalBrowser] = []
    @State private var defaultBrowserActive: Bool = false

    var body: some View {
        TabView {
            GeneralSettingsTab(
                settingsStore: settingsStore,
                profiles: profiles,
                defaultBrowserActive: defaultBrowserActive,
                onSetDefault: {
                    setAsDefaultBrowser()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        defaultBrowserActive = isDefaultBrowser()
                    }
                },
                onPreviewPicker: previewPicker
            )
            .tabItem {
                Label("General", systemImage: "gearshape")
            }

            ProfilesSettingsTab(
                settingsStore: settingsStore,
                profiles: $profiles,
                onRefresh: reloadAll
            )
            .tabItem {
                Label("Profiles", systemImage: "person.2")
            }

            RulesSettingsTab(
                settingsStore: settingsStore,
                profiles: profiles,
                otherBrowsers: otherBrowsers
            )
            .tabItem {
                Label("Rules", systemImage: "arrow.triangle.branch")
            }

            AboutSettingsTab()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .padding(16)
        .frame(width: 580, height: 450)
        .onAppear(perform: reloadAll)
        .onChange(of: settingsStore.settings.includeOtherChromeChannels) { _, _ in
            reloadAll()
        }
        .onChange(of: settingsStore.settings.profileOrder) { _, _ in
            profiles = refreshProfiles()
        }
        .onChange(of: settingsStore.settings.hiddenProfileIDs) { _, _ in
            profiles = refreshProfiles()
        }
    }

    private func reloadAll() {
        profiles = refreshProfiles()
        otherBrowsers = refreshOtherBrowsers()
        defaultBrowserActive = isDefaultBrowser()
    }
}

private struct GeneralSettingsTab: View {
    @ObservedObject var settingsStore: SettingsStore
    let profiles: [ChromeProfile]
    let defaultBrowserActive: Bool
    let onSetDefault: () -> Void
    let onPreviewPicker: () -> Void

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: defaultBrowserActive ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(defaultBrowserActive ? .green : .orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(defaultBrowserActive ? "Janus is your default browser" : "Janus is not set as your default browser")
                            .font(.headline)
                        Text(defaultBrowserActive
                             ? "Clicked links from other apps will route through Janus."
                             : "Set Janus as default so macOS sends clicked links here first.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !defaultBrowserActive {
                        Button("Set as Default") {
                            onSetDefault()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Link Behavior") {
                Picker("When a link is clicked", selection: $settingsStore.settings.routingBehavior) {
                    ForEach(RoutingBehavior.allCases, id: \.self) { behavior in
                        Text(behavior.title).tag(behavior)
                    }
                }

                if settingsStore.settings.routingBehavior == .defaultUnlessModifier {
                    Picker("Default Chrome profile", selection: defaultTargetBinding) {
                        Text("Ask if unset").tag(Optional<RouteTarget>.none)
                        ForEach(profiles) { profile in
                            Text(profile.displayName)
                                .tag(Optional(RouteTarget.chromeProfile(channel: profile.channel, directoryName: profile.directoryName)))
                        }
                    }
                }

                Picker("Picker placement", selection: $settingsStore.settings.pickerPlacement) {
                    ForEach(PickerPlacement.allCases, id: \.self) { placement in
                        Text(placement.title).tag(placement)
                    }
                }
            }

            Section("Options") {
                Toggle("Strip tracking parameters (utm_*, fbclid, gclid, …)", isOn: $settingsStore.settings.stripTrackingParameters)
                Toggle("Show other installed browsers below Chrome profiles", isOn: $settingsStore.settings.showOtherBrowsers)
                Toggle("Include Chrome Beta / Dev / Canary profiles", isOn: $settingsStore.settings.includeOtherChromeChannels)
            }

            Section {
                HStack {
                    Text("Tip: Hold Option (⌥) when clicking any link to force the picker even when a rule matches.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Preview Picker") {
                        onPreviewPicker()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var defaultTargetBinding: Binding<RouteTarget?> {
        Binding(
            get: { settingsStore.settings.defaultTarget },
            set: { settingsStore.settings.defaultTarget = $0 }
        )
    }
}

private struct ProfilesSettingsTab: View {
    @ObservedObject var settingsStore: SettingsStore
    @Binding var profiles: [ChromeProfile]
    let onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chrome Profiles")
                        .font(.headline)
                    Text("Order controls the 1–9 keyboard shortcuts in the picker.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    onRefresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }

            if profiles.isEmpty {
                ContentUnavailableView(
                    "No Chrome Profiles Found",
                    systemImage: "person.crop.circle.badge.exclamationmark",
                    description: Text("Open Google Chrome at least once so its Local State file exists.")
                )
            } else {
                List {
                    ForEach(Array(profiles.enumerated()), id: \.element.id) { idx, profile in
                        let isHidden = settingsStore.settings.hiddenProfileIDs.contains(profile.id)
                        HStack(spacing: 10) {
                            Text(isHidden ? "—" : "\(visibleRank(for: profile.id))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .frame(width: 20)

                            ProfileAvatarView(profile: profile, size: 28)
                                .opacity(isHidden ? 0.45 : 1.0)

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(profile.displayName)
                                        .fontWeight(.medium)
                                        .foregroundStyle(isHidden ? .secondary : .primary)
                                    if let channelLabel = profile.channel.shortLabel {
                                        Text(channelLabel)
                                            .font(.caption2)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.blue.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text([profile.email, profile.directoryName].compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Button {
                                    settingsStore.moveProfile(
                                        id: profile.id,
                                        direction: -1,
                                        currentOrder: profiles.map(\.id)
                                    )
                                } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == 0)

                                Button {
                                    settingsStore.moveProfile(
                                        id: profile.id,
                                        direction: 1,
                                        currentOrder: profiles.map(\.id)
                                    )
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == profiles.count - 1)

                                Button {
                                    settingsStore.toggleProfileHidden(id: profile.id)
                                } label: {
                                    Image(systemName: isHidden ? "eye.slash" : "eye")
                                        .foregroundStyle(isHidden ? .secondary : .primary)
                                }
                                .buttonStyle(.borderless)
                                .help(isHidden ? "Show in picker" : "Hide from picker")
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func visibleRank(for profileID: String) -> Int {
        let hidden = Set(settingsStore.settings.hiddenProfileIDs)
        let visible = profiles.filter { !hidden.contains($0.id) }
        return (visible.firstIndex(where: { $0.id == profileID }) ?? 0) + 1
    }
}

private struct RulesSettingsTab: View {
    @ObservedObject var settingsStore: SettingsStore
    let profiles: [ChromeProfile]
    let otherBrowsers: [ExternalBrowser]

    @State private var showingAddSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Routing Rules")
                        .font(.headline)
                    Text("Top matching rule wins. You can also Option-click any profile in the picker to add a domain rule.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingAddSheet = true
                } label: {
                    Label("Add Rule", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            if settingsStore.settings.rules.isEmpty {
                ContentUnavailableView(
                    "No Routing Rules Yet",
                    systemImage: "arrow.triangle.branch",
                    description: Text("Add a rule here, or Option-click (⌥) a profile in the picker to remember a domain.")
                )
            } else {
                List {
                    ForEach(Array(settingsStore.settings.rules.enumerated()), id: \.element.id) { idx, rule in
                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(
                                get: { rule.isEnabled },
                                set: { settingsStore.settings.rules[idx].isEnabled = $0 }
                            ))
                            .labelsHidden()

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(rule.displayTitle)
                                        .fontWeight(.medium)
                                        .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                                    if rule.openInIncognito {
                                        Text("Incognito")
                                            .font(.caption2)
                                            .foregroundStyle(.purple)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.purple.opacity(0.14))
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(ruleSubtitle(rule))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Button {
                                    guard idx > 0 else { return }
                                    settingsStore.settings.rules.swapAt(idx, idx - 1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx == 0)

                                Button {
                                    guard idx + 1 < settingsStore.settings.rules.count else { return }
                                    settingsStore.settings.rules.swapAt(idx, idx + 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(.borderless)
                                .disabled(idx + 1 >= settingsStore.settings.rules.count)

                                Button(role: .destructive) {
                                    settingsStore.settings.rules.remove(at: idx)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            AddRuleSheet(
                profiles: profiles,
                otherBrowsers: otherBrowsers,
                onAdd: { rule in
                    settingsStore.settings.rules.append(rule)
                }
            )
        }
    }

    private func ruleSubtitle(_ rule: RoutingRule) -> String {
        var parts: [String] = []
        if !rule.urlPattern.isEmpty {
            parts.append("URL: \(rule.urlPattern)")
        }
        if let source = rule.sourceAppBundleID, !source.isEmpty {
            parts.append("App: \(source)")
        }
        parts.append("→ \(targetLabel(rule.target))")
        return parts.joined(separator: "  ·  ")
    }

    private func targetLabel(_ target: RouteTarget) -> String {
        switch target {
        case let .chromeProfile(channel, dir):
            if let profile = profiles.first(where: { $0.channel == channel && $0.directoryName == dir }) {
                return "Chrome (\(profile.displayName))"
            }
            return "\(channel.displayName) (\(dir))"
        case let .browser(bundleID):
            if let browser = otherBrowsers.first(where: { $0.bundleIdentifier == bundleID }) {
                return browser.name
            }
            return bundleID
        }
    }
}

private struct AddRuleSheet: View {
    let profiles: [ChromeProfile]
    let otherBrowsers: [ExternalBrowser]
    let onAdd: (RoutingRule) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var urlPattern: String = ""
    @State private var sourceAppBundleID: String = ""
    @State private var selectedTarget: RouteTarget?
    @State private var openInIncognito: Bool = false

    private var runningApps: [(name: String, bundleID: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, let name = app.localizedName else { return nil }
                return (name, id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Routing Rule")
                .font(.title3.bold())

            Form {
                TextField("Label (optional)", text: $name, prompt: Text("e.g. Work GitHub"))
                TextField("URL pattern", text: $urlPattern, prompt: Text("e.g. company.com, *.internal.io, github.com/org/*"))

                HStack {
                    TextField("Source app bundle ID (optional)", text: $sourceAppBundleID, prompt: Text("e.g. com.tinyspeck.slackmacgap"))
                    Menu("Pick App") {
                        Button("Any app") { sourceAppBundleID = "" }
                        Divider()
                        ForEach(runningApps, id: \.bundleID) { app in
                            Button("\(app.name) (\(app.bundleID))") {
                                sourceAppBundleID = app.bundleID
                            }
                        }
                    }
                    .fixedSize()
                }

                Picker("Open in", selection: $selectedTarget) {
                    ForEach(profiles) { profile in
                        Text("Chrome — \(profile.displayName)")
                            .tag(Optional(RouteTarget.chromeProfile(channel: profile.channel, directoryName: profile.directoryName)))
                    }
                    if !otherBrowsers.isEmpty {
                        Divider()
                        ForEach(otherBrowsers) { browser in
                            Text(browser.name)
                                .tag(Optional(RouteTarget.browser(bundleIdentifier: browser.bundleIdentifier)))
                        }
                    }
                }

                Toggle("Open in Incognito / Private window", isOn: $openInIncognito)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Rule") {
                    guard let target = selectedTarget else { return }
                    let rule = RoutingRule(
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        urlPattern: urlPattern.trimmingCharacters(in: .whitespacesAndNewlines),
                        sourceAppBundleID: sourceAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? nil
                            : sourceAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines),
                        target: target,
                        openInIncognito: openInIncognito,
                        isEnabled: true
                    )
                    onAdd(rule)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear {
            if selectedTarget == nil, let first = profiles.first {
                selectedTarget = .chromeProfile(channel: first.channel, directoryName: first.directoryName)
            }
        }
    }

    private var canSave: Bool {
        let hasCondition = !urlPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !sourceAppBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasCondition && selectedTarget != nil
    }
}

private struct AboutSettingsTab: View {
    var body: some View {
        VStack(spacing: 14) {
            JanusMarkView(size: 46)
                .foregroundStyle(Color.accentColor)
                .padding(.top, 12)

            VStack(spacing: 4) {
                Text("Janus")
                    .font(.title2.bold())
                Text("macOS Chrome Profile Gateway")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            GroupBox("Picker Shortcuts") {
                VStack(alignment: .leading, spacing: 6) {
                    shortcutRow("1 – 9", "Open immediately in that profile")
                    shortcutRow("↑ / ↓ / Tab + ↵", "Select and open")
                    shortcutRow("Type letters", "Filter profiles by name or email")
                    shortcutRow("⇧ + click / key", "Open in Incognito window")
                    shortcutRow("⌥ + click / key", "Open and always use for this domain")
                    shortcutRow("⌘C", "Copy cleaned URL and dismiss")
                    shortcutRow("Esc", "Cancel and return focus")
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Link("github.com/jsholmes/janus", destination: URL(string: "https://github.com/jsholmes/janus")!)
                .font(.caption)

            Spacer()
        }
        .padding(.horizontal, 12)
    }

    private func shortcutRow(_ keys: String, _ desc: String) -> some View {
        HStack {
            Text(keys)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .frame(width: 130, alignment: .leading)
            Text(desc)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}
