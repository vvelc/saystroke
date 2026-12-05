import Foundation

/// Rules every profile must pass before it is installed from the catalog or a file.
/// Mirrored by tools/validate_profiles.py, which the repo's CI runs on contributed profiles.
enum Validation {
    static let maxSteps = 30
    static let maxMs = 5000

    static func problems(in p: Profile) -> [String] {
        var out: [String] = []
        if p.name.trimmingCharacters(in: .whitespaces).isEmpty { out.append(L("The profile has no name.")) }
        let matches = p.appMatch.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if matches.isEmpty {
            out.append(L("The profile must say which game it is for (app match), so it never acts in other apps."))
        }
        for m in matches where m.count < 3 {
            out.append(String(format: L("App match “%@” is too short."), m))
        }
        if p.commands.isEmpty { out.append(L("The profile has no commands.")) }
        var seen = Set<String>()
        for (i, c) in p.commands.enumerated() {
            let where_ = String(format: L("Command %d"), i + 1)
            if c.phrases.allSatisfy({ Matcher.words($0).isEmpty }) {
                out.append("\(where_): " + L("no phrase."))
            }
            for ph in c.phrases {
                let norm = Matcher.words(ph).joined(separator: " ")
                if norm.isEmpty { continue }
                if c.isEnabled && !seen.insert(norm).inserted {
                    out.append("\(where_): " + String(format: L("the phrase “%@” is used twice."), norm))
                }
            }
            if c.steps.isEmpty { out.append("\(where_): " + L("no steps.")) }
            if c.steps.count > maxSteps { out.append("\(where_): " + L("too many steps.")) }
            for s in c.steps {
                let actions = [s.key, s.down, s.up, s.mouse].compactMap { $0 }.count + (s.waitMs != nil ? 1 : 0)
                if actions != 1 { out.append("\(where_): " + L("each step must do exactly one thing.")); continue }
                if let k = s.keyName, KeyCodes.code(k) == nil {
                    out.append("\(where_): " + String(format: L("unknown key “%@”."), k))
                }
                if let m = s.mouse, MouseButtons.button(m) == nil {
                    out.append("\(where_): " + String(format: L("unknown mouse button “%@”."), m))
                }
                for ms in [s.waitMs, s.holdMs].compactMap({ $0 }) where ms < 0 || ms > maxMs {
                    out.append("\(where_): " + String(format: L("times must be between 0 and %d ms."), maxMs))
                }
            }
        }
        return out
    }
}
