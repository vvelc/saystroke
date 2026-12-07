import AppKit
import SwiftUI

/// Cover art for a game, found on Steam by the profile's name (like Heroic does) and cached on disk.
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

    /// Steam's public store search. An exact name match wins; otherwise only the top result, and only
    /// if one name starts with the other ("Ready or Not" / "Ready or Not: Supporter Edition").
    /// A wrong cover is worse than the monogram, so anything looser is a miss.
    private static func steamID(for name: String, key: String) async -> Int? {
        var c = URLComponents(string: "https://store.steampowered.com/api/storesearch/")!
        c.queryItems = [.init(name: "term", value: name), .init(name: "l", value: "english"), .init(name: "cc", value: "US")]
        struct Result: Decodable { struct Item: Decodable { let type: String?; let name: String; let id: Int }; let items: [Item] }
        guard let url = c.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Result.self, from: data) else { return nil }
        let apps = r.items.filter { ($0.type ?? "app") == "app" }
        if let exact = apps.first(where: { normalize($0.name) == key }) { return exact.id }
        guard let top = apps.first, key.count >= 4 else { return nil }
        let n = normalize(top.name)
        return n.hasPrefix(key) || key.hasPrefix(n) ? top.id : nil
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
