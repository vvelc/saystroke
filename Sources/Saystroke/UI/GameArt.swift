import AppKit
import SwiftUI

/// Cover art for a profile: the icon of an installed Mac app with that name, or else the cover of
/// the Steam game with exactly that name (like Heroic does), cached on disk.
/// Only the game's name is sent. Nothing is bundled, so no artwork is redistributed.
@MainActor
final class GameArt {
    static let shared = GameArt()

    private var memory: [String: NSImage] = [:]
    private var inFlight: [String: Task<NSImage?, Never>] = [:]
    private let dir = Store.root.appendingPathComponent("Art", isDirectory: true)
    /// After a failed lookup, don't ask Steam again for a week.
    private let retryAfter: TimeInterval = 7 * 24 * 3600

    func image(for name: String) async -> NSImage? {
        let key = Self.normalize(name)
        guard !key.isEmpty else { return nil }
        if let img = memory[key] { return img }
        if let running = inFlight[key] { return await running.value }
        let task = Task { await self.load(name: name, key: key) }
        inFlight[key] = task
        let img = await task.value
        inFlight[key] = nil
        if let img { memory[key] = img }
        return img
    }

    private func load(name: String, key: String) async -> NSImage? {
        // A profile for a Mac app (Safari, Blender, a native game) gets that app's own icon.
        if let icon = Self.installedAppIcon(key: key) { return icon }
        let file = dir.appendingPathComponent(key.replacingOccurrences(of: " ", with: "-") + ".jpg")
        let miss = file.appendingPathExtension("none")
        if let img = NSImage(contentsOf: file) { return img }
        if let at = (try? miss.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           Date().timeIntervalSince(at) < retryAfter { return nil }

        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let id = await Self.steamID(for: name, key: key) else {
            FileManager.default.createFile(atPath: miss.path, contents: nil)
            Log.write("Game art: no Steam match for \"\(name)\"")
            return nil
        }
        let base = "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/\(id)/"
        for asset in ["library_600x900_2x.jpg", "library_600x900.jpg", "header.jpg"] {
            guard let url = URL(string: base + asset),
                  let (data, resp) = try? await URLSession.shared.data(from: url),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let img = NSImage(data: data) else { continue }
            try? data.write(to: file, options: .atomic)
            try? FileManager.default.removeItem(at: miss)
            Log.write("Game art: \"\(name)\" → Steam app \(id) (\(asset))")
            return img
        }
        FileManager.default.createFile(atPath: miss.path, contents: nil)
        return nil
    }

    /// Steam's public store search, exact name only: "Safari" must not become "Safari-TV".
    /// A wrong cover is worse than the monogram.
    private static func steamID(for name: String, key: String) async -> Int? {
        var c = URLComponents(string: "https://store.steampowered.com/api/storesearch/")!
        c.queryItems = [.init(name: "term", value: name), .init(name: "l", value: "english"), .init(name: "cc", value: "US")]
        struct Result: Decodable { struct Item: Decodable { let type: String?; let name: String; let id: Int }; let items: [Item] }
        guard let url = c.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Result.self, from: data) else { return nil }
        return r.items.first { ($0.type ?? "app") == "app" && normalize($0.name) == key }?.id
    }

    /// An installed app whose name is the profile's name, in the usual app folders and one level of
    /// subfolders ("Adobe Photoshop 2025/Adobe Photoshop 2025.app").
    private static func installedAppIcon(key: String) -> NSImage? {
        let fm = FileManager.default
        let roots = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                     fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        func apps(in dir: String) -> [String] {
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).map { (dir as NSString).appendingPathComponent($0) }
        }
        for root in roots {
            for path in apps(in: root) {
                let candidates = path.hasSuffix(".app") ? [path] : apps(in: path).filter { $0.hasSuffix(".app") }
                for app in candidates where normalize(((app as NSString).lastPathComponent as NSString).deletingPathExtension) == key {
                    return NSWorkspace.shared.icon(forFile: app)
                }
            }
        }
        return nil
    }

    static func normalize(_ s: String) -> String {
        s.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }
}

private struct GameArtEnabledKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// Whether tiles may fetch cover art from Steam (Settings → General).
    var gameArtEnabled: Bool {
        get { self[GameArtEnabledKey.self] }
        set { self[GameArtEnabledKey.self] = newValue }
    }
}
