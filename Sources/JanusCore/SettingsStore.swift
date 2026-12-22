import Combine
import Foundation

@MainActor
public final class SettingsStore: ObservableObject {
    @Published public var settings: JanusSettings {
        didSet {
            save()
        }
    }

    private let fileURL: URL

    public init(fileURL: URL = SettingsStore.defaultFileURL) {
        self.fileURL = fileURL
        self.settings = Self.load(from: fileURL)
    }

    public static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Janus/settings.json")
    }

    public func addDomainRule(
        for url: URL,
        target: RouteTarget,
        incognito: Bool = false
    ) {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return }
        let normalizedHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host

        if let existingIndex = settings.rules.firstIndex(where: {
            $0.urlPattern.lowercased() == normalizedHost && ($0.sourceAppBundleID?.isEmpty ?? true)
        }) {
            settings.rules[existingIndex].target = target
            settings.rules[existingIndex].openInIncognito = incognito
            settings.rules[existingIndex].isEnabled = true
        } else {
            let rule = RoutingRule(
                name: normalizedHost,
                urlPattern: normalizedHost,
                sourceAppBundleID: nil,
                target: target,
                openInIncognito: incognito,
                isEnabled: true
            )
            settings.rules.insert(rule, at: 0)
        }
    }

    public func moveProfile(id: String, direction: Int, currentOrder: [String]) {
        var order = currentOrder
        guard let index = order.firstIndex(of: id) else { return }
        let newIndex = max(0, min(order.count - 1, index + direction))
        guard newIndex != index else { return }
        let item = order.remove(at: index)
        order.insert(item, at: newIndex)
        settings.profileOrder = order
    }

    public func toggleProfileHidden(id: String) {
        if let idx = settings.hiddenProfileIDs.firstIndex(of: id) {
            settings.hiddenProfileIDs.remove(at: idx)
        } else {
            settings.hiddenProfileIDs.append(id)
        }
    }

    private static func load(from url: URL) -> JanusSettings {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(JanusSettings.self, from: data)
        else {
            return JanusSettings()
        }
        return decoded
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(settings) else { return }
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
