import AppKit
import JanusCore
import SwiftUI

struct PickerSelectionAction: Sendable {
    let target: RouteTarget
    let incognito: Bool
    let saveDomainRule: Bool
}

@MainActor
final class PickerViewModel: ObservableObject {
    @Published var link: IncomingLink
    @Published var profiles: [ChromeProfile]
    @Published var otherBrowsers: [ExternalBrowser]
    @Published var filterText: String = "" {
        didSet {
            clampSelection()
        }
    }
    @Published var selectedIndex: Int = 0
    @Published var isShiftHeld: Bool = false
    @Published var isOptionHeld: Bool = false
    @Published var copiedFeedback: Bool = false

    let onSelect: (PickerSelectionAction) -> Void
    let onCopyURL: () -> Void
    let onDismiss: () -> Void

    init(
        link: IncomingLink,
        profiles: [ChromeProfile],
        otherBrowsers: [ExternalBrowser],
        onSelect: @escaping (PickerSelectionAction) -> Void,
        onCopyURL: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.link = link
        self.profiles = profiles
        self.otherBrowsers = otherBrowsers
        self.onSelect = onSelect
        self.onCopyURL = onCopyURL
        self.onDismiss = onDismiss
    }

    var filteredProfiles: [ChromeProfile] {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return profiles }
        return profiles.filter { profile in
            profile.displayName.lowercased().contains(query)
                || (profile.email?.lowercased().contains(query) ?? false)
                || (profile.gaiaName?.lowercased().contains(query) ?? false)
                || profile.directoryName.lowercased().contains(query)
        }
    }

    var filteredOtherBrowsers: [ExternalBrowser] {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return otherBrowsers }
        return otherBrowsers.filter { $0.name.lowercased().contains(query) }
    }

    var totalSelectableCount: Int {
        filteredProfiles.count + filteredOtherBrowsers.count
    }

    func moveSelection(delta: Int) {
        let count = totalSelectableCount
        guard count > 0 else {
            selectedIndex = 0
            return
        }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    func clampSelection() {
        let count = totalSelectableCount
        if count == 0 {
            selectedIndex = 0
        } else if selectedIndex >= count {
            selectedIndex = count - 1
        }
    }

    func target(at index: Int) -> RouteTarget? {
        let profiles = filteredProfiles
        if index >= 0 && index < profiles.count {
            let p = profiles[index]
            return .chromeProfile(channel: p.channel, directoryName: p.directoryName)
        }
        let browserIdx = index - profiles.count
        let browsers = filteredOtherBrowsers
        if browserIdx >= 0 && browserIdx < browsers.count {
            return .browser(bundleIdentifier: browsers[browserIdx].bundleIdentifier)
        }
        return nil
    }

    func selectCurrent(incognito: Bool? = nil, saveRule: Bool? = nil) {
        guard let target = target(at: selectedIndex) else { return }
        onSelect(
            PickerSelectionAction(
                target: target,
                incognito: incognito ?? isShiftHeld,
                saveDomainRule: saveRule ?? isOptionHeld
            )
        )
    }

    func selectShortcutNumber(_ number: Int, incognito: Bool? = nil, saveRule: Bool? = nil) {
        let idx = number - 1
        guard let target = target(at: idx) else { return }
        onSelect(
            PickerSelectionAction(
                target: target,
                incognito: incognito ?? isShiftHeld,
                saveDomainRule: saveRule ?? isOptionHeld
            )
        )
    }

    var displayHost: String {
        if let host = link.effectiveURL.host, !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return link.effectiveURL.absoluteString
    }

    var displayPath: String {
        var suffix = link.effectiveURL.path
        if let query = link.effectiveURL.query, !query.isEmpty {
            suffix += "?\(query)"
        }
        if let fragment = link.effectiveURL.fragment, !fragment.isEmpty {
            suffix += "#\(fragment)"
        }
        return suffix == "/" ? "" : suffix
    }
}

struct PickerView: View {
    @ObservedObject var viewModel: PickerViewModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerView

            if !viewModel.filterText.isEmpty {
                filterBar
            }

            Divider()
                .opacity(0.45)

            if viewModel.filteredProfiles.isEmpty && viewModel.filteredOtherBrowsers.isEmpty {
                emptyStateView
            } else if viewModel.totalSelectableCount <= 7 {
                profilesListContent
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    profilesListContent
                }
                .frame(height: 360)
            }

            Divider()
                .opacity(0.45)

            footerView
        }
        .frame(width: 356)
        .background(VisualEffectBackground(material: .popover, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark
                        ? Color.white.opacity(0.14)
                        : Color.black.opacity(0.10),
                    lineWidth: 1
                )
        )
    }

    private var profilesListContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(viewModel.filteredProfiles.enumerated()), id: \.element.id) { idx, profile in
                ProfileRowView(
                    profile: profile,
                    shortcutNumber: viewModel.filterText.isEmpty && idx < 9 ? idx + 1 : nil,
                    isSelected: viewModel.selectedIndex == idx,
                    isShiftHeld: viewModel.isShiftHeld,
                    isOptionHeld: viewModel.isOptionHeld,
                    domainLabel: viewModel.displayHost,
                    onHover: { hovering in
                        if hovering { viewModel.selectedIndex = idx }
                    },
                    onOpen: { incognito, saveRule in
                        viewModel.onSelect(
                            PickerSelectionAction(
                                target: .chromeProfile(
                                    channel: profile.channel,
                                    directoryName: profile.directoryName
                                ),
                                incognito: incognito,
                                saveDomainRule: saveRule
                            )
                        )
                    }
                )
            }

            if !viewModel.filteredOtherBrowsers.isEmpty {
                otherBrowsersSection
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }

    private var headerView: some View {
        HStack(alignment: .center, spacing: 8) {
            JanusMarkView(size: 16)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(viewModel.displayHost)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let source = viewModel.link.sourceApp {
                        Text("from \(source.name)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.07))
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }

                    if !viewModel.link.removedTrackingParams.isEmpty {
                        Text("-\(viewModel.link.removedTrackingParams.count) tracker\(viewModel.link.removedTrackingParams.count == 1 ? "" : "s")")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.12))
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }
                }

                if !viewModel.displayPath.isEmpty {
                    Text(viewModel.displayPath)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 4)

            Button {
                viewModel.onCopyURL()
            } label: {
                Image(systemName: viewModel.copiedFeedback ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(viewModel.copiedFeedback ? .green : .secondary)
                    .frame(width: 24, height: 24)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Copy link (⌘C)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .help(viewModel.link.effectiveURL.absoluteString)
    }

    private var filterBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(viewModel.filterText)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Button {
                viewModel.filterText = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var otherBrowsersSection: some View {
        let baseIndex = viewModel.filteredProfiles.count
        return VStack(alignment: .leading, spacing: 5) {
            Text("OTHER BROWSERS")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 8)
                .padding(.top, 6)

            ForEach(Array(viewModel.filteredOtherBrowsers.enumerated()), id: \.element.id) { offset, browser in
                let globalIndex = baseIndex + offset
                let shortcut = viewModel.filterText.isEmpty && globalIndex < 9 ? globalIndex + 1 : nil
                OtherBrowserRowView(
                    browser: browser,
                    shortcutNumber: shortcut,
                    isSelected: viewModel.selectedIndex == globalIndex,
                    onHover: { hovering in
                        if hovering { viewModel.selectedIndex = globalIndex }
                    },
                    onOpen: {
                        viewModel.onSelect(
                            PickerSelectionAction(
                                target: .browser(bundleIdentifier: browser.bundleIdentifier),
                                incognito: viewModel.isShiftHeld,
                                saveDomainRule: viewModel.isOptionHeld
                            )
                        )
                    }
                )
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 6) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.system(size: 22))
                .foregroundStyle(.secondary)
            Text(viewModel.filterText.isEmpty ? "No Chrome profiles found" : "No profiles match \"\(viewModel.filterText)\"")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var footerView: some View {
        HStack(spacing: 10) {
            if viewModel.isOptionHeld {
                Label("Click or press 1–9 to always open \(viewModel.displayHost) in profile", systemImage: "pin.fill")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
            } else if viewModel.isShiftHeld {
                Label("Incognito window", systemImage: "eyeglasses")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.purple)
            } else {
                HStack(spacing: 9) {
                    hintChip(keys: "1–9", label: "open")
                    hintChip(keys: "⇧", label: "incognito")
                    hintChip(keys: "⌥", label: "remember")
                    hintChip(keys: "Esc", label: "cancel")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func hintChip(keys: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Color.primary.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }
}

private struct ProfileRowView: View {
    let profile: ChromeProfile
    let shortcutNumber: Int?
    let isSelected: Bool
    let isShiftHeld: Bool
    let isOptionHeld: Bool
    let domainLabel: String
    let onHover: (Bool) -> Void
    let onOpen: (_ incognito: Bool, _ saveRule: Bool) -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            ProfileAvatarView(profile: profile, size: 34)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(profile.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let channelLabel = profile.channel.shortLabel {
                        Text(channelLabel)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.blue)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    if profile.isLastUsed {
                        Text("Recent")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.07))
                            .clipShape(Capsule())
                    }
                }

                if let subtitle = profile.subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 6)

            if isHovered || isSelected {
                HStack(spacing: 4) {
                    Button {
                        onOpen(true, false)
                    } label: {
                        Image(systemName: "eyeglasses")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(isShiftHeld ? .purple : .secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(isShiftHeld ? 0.14 : 0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Open in Incognito (⇧-click)")

                    Button {
                        onOpen(false, true)
                    } label: {
                        Image(systemName: "pin")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isOptionHeld ? .orange : .secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(isOptionHeld ? 0.14 : 0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Open & always use for \(domainLabel) (⌥-click)")
                }
            }

            if let shortcutNumber {
                Text("\(shortcutNumber)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isSelected ? 0.13 : 0.06))
                    )
            } else if isSelected {
                Text("↵")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.11))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(rowBackground)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
            onHover(hovering)
        }
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            onOpen(flags.contains(.shift), flags.contains(.option))
        }
    }

    private var rowBackground: Color {
        if isSelected {
            if isOptionHeld {
                return Color.orange.opacity(0.16)
            }
            if isShiftHeld {
                return Color.purple.opacity(0.16)
            }
            return Color.accentColor.opacity(0.18)
        }
        return Color.clear
    }
}

private struct OtherBrowserRowView: View {
    let browser: ExternalBrowser
    let shortcutNumber: Int?
    let isSelected: Bool
    let onHover: (Bool) -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: browser.appPath))
                .resizable()
                .frame(width: 24, height: 24)

            Text(browser.name)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)

            Spacer()

            if let shortcutNumber {
                Text("\(shortcutNumber)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isSelected ? 0.13 : 0.06))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover(perform: onHover)
        .onTapGesture(perform: onOpen)
    }
}

@MainActor
private enum AvatarImageCache {
    private static var cache: [String: NSImage] = [:]

    static func image(atPath path: String) -> NSImage? {
        if let existing = cache[path] {
            return existing
        }
        guard let loaded = NSImage(contentsOfFile: path) else { return nil }
        cache[path] = loaded
        return loaded
    }
}

struct ProfileAvatarView: View {
    let profile: ChromeProfile
    let size: CGFloat

    var body: some View {
        ZStack {
            if let avatarPath = profile.avatarPath, let nsImage = AvatarImageCache.image(atPath: avatarPath) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(accentSwiftUIColor.gradient)
                    .frame(width: size, height: size)
                    .overlay(
                        Text(profile.initials)
                            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    )
            }
        }
        .overlay(
            Circle()
                .strokeBorder(accentSwiftUIColor.opacity(0.85), lineWidth: 1.75)
        )
    }

    private var accentSwiftUIColor: Color {
        guard let rgb = profile.accentColor else {
            return .accentColor
        }
        // Chrome dark-theme profile highlight colors can be very dark; lift
        // luminance slightly so the avatar ring remains crisp in Dark Mode.
        let luminance = 0.299 * rgb.red + 0.587 * rgb.green + 0.114 * rgb.blue
        if luminance < 0.35 {
            let boost = (0.48 - luminance)
            return Color(
                red: min(1.0, rgb.red + boost),
                green: min(1.0, rgb.green + boost),
                blue: min(1.0, rgb.blue + boost)
            )
        }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
