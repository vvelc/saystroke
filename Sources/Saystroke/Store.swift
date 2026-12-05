import Foundation

/// Files on disk:
///   ~/Library/Application Support/Saystroke/settings.json
///   ~/Library/Application Support/Saystroke/profiles/<id>.json
/// `--data <dir>` points everything at another folder (used for tests).
enum Store {
    static let root: URL = {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--data"), i + 1 < args.count {
            return URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Saystroke", isDirectory: true)
    }()
    static var profilesDir: URL { root.appendingPathComponent("profiles", isDirectory: true) }
    static var settingsURL: URL { root.appendingPathComponent("settings.json") }

    static func profileURL(_ id: String) -> URL { profilesDir.appendingPathComponent("\(id).json") }

    // MARK: settings

    static func loadSettings() -> AppSettings {
        guard let d = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(AppSettings.self, from: d) else { return AppSettings() }
        return s
    }

    static func save(_ s: AppSettings) {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try? enc.encode(s).write(to: settingsURL, options: .atomic)
    }

    // MARK: profiles

    /// Loads every profile; installs the bundled ones the first time.
    static func loadProfiles() -> (profiles: [Profile], errors: [String]) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: profilesDir.path) {
            try? fm.createDirectory(at: profilesDir, withIntermediateDirectories: true)
            if !migrateLegacy() { installBundled() }
        }
        var out: [Profile] = [], errors: [String] = []
        let files = (try? fm.contentsOfDirectory(at: profilesDir, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.pathExtension == "json" {
            do {
                var p = try decodeProfile(Data(contentsOf: f))
                p.id = f.deletingPathExtension().lastPathComponent
                out.append(p)
            } catch {
                errors.append("\(f.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return (out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }, errors)
    }

    static func decodeProfile(_ data: Data) throws -> Profile {
        try JSONDecoder().decode(Profile.self, from: data)
    }

    /// Writes a profile with one command per line, so it stays easy to edit by hand.
    static func encodeProfile(_ p: Profile) throws -> Data {
        let compact = JSONEncoder(); compact.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        let pretty = JSONEncoder(); pretty.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var head = p; head.commands = []
        var top = String(decoding: try pretty.encode(head), as: UTF8.self)
        let lines = try p.commands.map { "    " + String(decoding: try compact.encode($0), as: UTF8.self) }
        let body = lines.isEmpty ? "[]" : "[\n" + lines.joined(separator: ",\n") + "\n  ]"
        if let r = top.range(of: "\"commands\" : [\n\n  ]") ?? top.range(of: "\"commands\" : [\n  ]")
            ?? top.range(of: "\"commands\" : []") {
            top.replaceSubrange(r, with: "\"commands\" : " + body)
            return Data((top + "\n").utf8)
        }
        return try pretty.encode(p)
    }

    static func save(_ p: Profile) throws {
        try FileManager.default.createDirectory(at: profilesDir, withIntermediateDirectories: true)
        try encodeProfile(p).write(to: profileURL(p.id), options: .atomic)
    }

    static func delete(_ p: Profile) {
        try? FileManager.default.trashItem(at: profileURL(p.id), resultingItemURL: nil)
    }

    /// Unused id based on the name ("ready-or-not", "ready-or-not-2", …).
    static func freeID(for name: String, existing: [Profile]) -> String {
        let base = Profile.slug(name)
        var id = base, n = 2
        while existing.contains(where: { $0.id == id }) { id = "\(base)-\(n)"; n += 1 }
        return id
    }

    static var bundledProfilesDir: URL? {
        Bundle.main.url(forResource: "profiles", withExtension: nil)
    }

    private static func installBundled() {
        guard let dir = bundledProfilesDir,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        for f in files where f.pathExtension == "json" && f.lastPathComponent != "index.json" {
            try? FileManager.default.copyItem(at: f, to: profilesDir.appendingPathComponent(f.lastPathComponent))
        }
        Log.write("Installed bundled profiles")
    }

    /// The prototype kept one commands.json (in Saystroke/ or VozJuegos/). Turn it into a profile.
    private static func migrateLegacy() -> Bool {
        struct Legacy: Codable {
            var appFilter: String?; var ignoreAppFilter: Bool?; var locale: String?
            var cooldownMs: Int?; var defaultHoldMs: Int?; var restartSeconds: Int?
            var echoCancellation: Bool?; var commands: [Command]
        }
        let parent = root.deletingLastPathComponent()
        let candidates = [root.appendingPathComponent("commands.json"),
                          parent.appendingPathComponent("VozJuegos/commands.json")]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
              let data = try? Data(contentsOf: url),
              let old = try? JSONDecoder().decode(Legacy.self, from: data) else { return false }
        let filter = old.appFilter ?? "readyornot"
        let isRoN = filter.lowercased().contains("readyornot")
        let p = Profile(id: isRoN ? "ready-or-not" : Profile.slug(filter), name: isRoN ? "Ready or Not" : filter,
                        author: nil, description: L("Migrated from the first version."),
                        appMatch: [filter], locale: old.locale, cooldownMs: old.cooldownMs,
                        defaultHoldMs: old.defaultHoldMs, commands: old.commands)
        try? save(p)
        var s = loadSettings()
        s.echoCancellation = old.echoCancellation ?? false
        s.restartSeconds = old.restartSeconds ?? 50
        save(s)
        try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("migrated"))
        Log.write("Migrated \(url.path) to profile \(p.id)")
        return true
    }
}

enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Saystroke.log")
    private static let queue = DispatchQueue(label: "saystroke.log")
    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    static func write(_ s: String) {
        let line = "\(fmt.string(from: Date())) \(s)\n"
        queue.async {
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
            } else {
                try? line.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
}
