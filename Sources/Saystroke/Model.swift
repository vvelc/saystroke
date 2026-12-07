import Foundation

/// One action inside a command. Exactly one action field is used per step:
///   {"key": "F7", "holdMs": 50}            tap a key (down, hold, up)
///   {"down": "shift"} / {"up": "shift"}     press or release only
///   {"waitMs": 250}                         pause
///   {"mouse": "middle", "holdMs": 50}       click: left, right, middle, button4, button5
struct Step: Codable, Hashable {
    var key: String?
    var down: String?
    var up: String?
    var holdMs: Int?
    var waitMs: Int?
    var mouse: String?

    enum Kind: String, CaseIterable, Identifiable {
        case tap, down, up, wait, mouse
        var id: String { rawValue }
        var label: String {
            switch self {
            case .tap: return L("Press key")
            case .down: return L("Hold key down")
            case .up: return L("Release key")
            case .wait: return L("Wait")
            case .mouse: return L("Mouse click")
            }
        }
    }

    var kind: Kind {
        if key != nil { return .tap }
        if down != nil { return .down }
        if up != nil { return .up }
        if mouse != nil { return .mouse }
        return .wait
    }

    static func make(_ kind: Kind, key: String = "Z") -> Step {
        switch kind {
        case .tap: return Step(key: key)
        case .down: return Step(down: key)
        case .up: return Step(up: key)
        case .wait: return Step(waitMs: 250)
        case .mouse: return Step(mouse: "middle")
        }
    }

    /// The key this step uses, whatever its kind.
    var keyName: String? {
        get { key ?? down ?? up }
        set {
            switch kind {
            case .tap: key = newValue
            case .down: down = newValue
            case .up: up = newValue
            default: break
            }
        }
    }

    /// Human-readable summary, used in previews ("F7", "Middle click", "Wait 250 ms").
    var summary: String {
        switch kind {
        case .tap: return KeyCodes.display(key ?? "?") + (holdMs.map { " (\($0) ms)" } ?? "")
        case .down: return String(format: L("Hold %@"), KeyCodes.display(down ?? "?"))
        case .up: return String(format: L("Release %@"), KeyCodes.display(up ?? "?"))
        case .wait: return String(format: L("Wait %d ms"), waitMs ?? 0)
        case .mouse: return MouseButtons.display(mouse ?? "?")
        }
    }
}

struct Command: Codable, Hashable, Identifiable {
    var phrases: [String]
    var steps: [Step]
    var disabled: Bool?
    var note: String?

    // Stable identity for SwiftUI lists, not saved.
    var id = UUID()
    enum CodingKeys: String, CodingKey { case phrases, steps, disabled, note }

    var title: String { phrases.first ?? L("(no phrase)") }
    var summary: String { steps.map(\.summary).joined(separator: " → ") }
    var isEnabled: Bool { disabled != true }
}

/// A set of commands for one game. Lives in profiles/<id>.json.
struct Profile: Codable, Hashable, Identifiable {
    var schema: Int? = 1
    var id: String
    var name: String
    var author: String?
    var description: String?
    /// Active when the frontmost app's name contains any of these (case-insensitive).
    /// Windows games under CrossOver show up as their .exe name.
    var appMatch: [String]
    var locale: String?
    var cooldownMs: Int?
    var defaultHoldMs: Int?
    var commands: [Command]

    var localeID: String { locale ?? "en-US" }
    var cooldown: Double { Double(cooldownMs ?? 1200) / 1000 }
    var hold: Int { defaultHoldMs ?? 50 }
    var activeCommands: [Command] { commands.filter(\.isEnabled) }

    func matches(_ frontmost: String) -> Bool {
        let f = frontmost.lowercased()
        return appMatch.contains { !$0.isEmpty && f.contains($0.lowercased()) }
    }

    static func slug(_ s: String) -> String {
        let allowed = s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let slug = String(allowed).split(separator: "-").joined(separator: "-")
        return slug.isEmpty ? "profile" : slug
    }

    static func blank(named name: String) -> Profile {
        Profile(id: slug(name), name: name, appMatch: [], locale: "en-US",
                commands: [Command(phrases: ["hello"], steps: [Step(key: "H")])])
    }
}

enum ListenMode: String, Codable, CaseIterable, Identifiable {
    case always, hold, toggle
    var id: String { rawValue }
    var label: String {
        switch self {
        case .always: return L("Always listening")
        case .hold: return L("Hold to talk")
        case .toggle: return L("Press to toggle")
        }
    }
}

struct AppSettings: Codable, Equatable {
    var enabled = true
    var listenMode: ListenMode = .always
    /// Key or mouse button for push-to-talk, e.g. "F13", "button4".
    var pushToTalkKey: String = "button4"
    var sounds = true
    var echoCancellation = false
    var testMode = false
    var restartSeconds = 50
    var onboardingDone = false
    /// Look up each profile's cover art on Steam by its name.
    var gameArt = true
    var catalogURL = "https://raw.githubusercontent.com/vvelc/saystroke/main/profiles/index.json"

    init() {}
    // Tolerate missing keys so older settings files keep loading.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let def = AppSettings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? def.enabled
        listenMode = try c.decodeIfPresent(ListenMode.self, forKey: .listenMode) ?? def.listenMode
        pushToTalkKey = try c.decodeIfPresent(String.self, forKey: .pushToTalkKey) ?? def.pushToTalkKey
        sounds = try c.decodeIfPresent(Bool.self, forKey: .sounds) ?? def.sounds
        echoCancellation = try c.decodeIfPresent(Bool.self, forKey: .echoCancellation) ?? def.echoCancellation
        testMode = try c.decodeIfPresent(Bool.self, forKey: .testMode) ?? def.testMode
        restartSeconds = try c.decodeIfPresent(Int.self, forKey: .restartSeconds) ?? def.restartSeconds
        onboardingDone = try c.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? def.onboardingDone
        gameArt = try c.decodeIfPresent(Bool.self, forKey: .gameArt) ?? def.gameArt
        catalogURL = try c.decodeIfPresent(String.self, forKey: .catalogURL) ?? def.catalogURL
    }
}

/// Localized string (English is the key; translations in Resources/<lang>.lproj).
func L(_ s: String) -> String { NSLocalizedString(s, comment: "") }
