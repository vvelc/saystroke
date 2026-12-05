import Foundation

/// Finds command phrases inside a (partial) transcript, word by word.
struct Matcher {
    struct Entry { let words: [String]; let command: Int }
    struct Hit { let command: Int; let end: Int; let ambiguous: Bool }

    private let entries: [Entry]  // longest phrases first
    var allEntries: [Entry] { entries }

    init(commands: [Command]) {
        var e: [Entry] = []
        for (i, c) in commands.enumerated() {
            for p in c.phrases {
                let w = Matcher.words(p)
                if !w.isEmpty { e.append(Entry(words: w, command: i)) }
            }
        }
        entries = e.sorted { $0.words.count > $1.words.count }
    }

    static func words(_ s: String) -> [String] {
        s.lowercased()
            .map { $0.isLetter || $0.isNumber || $0 == "'" ? $0 : " " }
            .reduce(into: "") { $0.append($1) }
            .split(separator: " ").map(String.init)
    }

    /// First phrase that starts at or after `start`. `ambiguous` = it ends the transcript and a
    /// longer phrase begins with it (e.g. "open" vs "open menu"), so the caller may wait a moment.
    func find(in w: [String], from start: Int) -> Hit? {
        guard start < w.count else { return nil }
        for i in start..<w.count {
            for e in entries where i + e.words.count <= w.count && Array(w[i..<i + e.words.count]) == e.words {
                let end = i + e.words.count
                let longer = entries.contains {
                    $0.words.count > e.words.count && Array($0.words.prefix(e.words.count)) == e.words
                }
                return Hit(command: e.command, end: end, ambiguous: end == w.count && longer)
            }
        }
        return nil
    }
}

extension Matcher {
    struct Suggestion { let command: Int; let phrase: String; let score: Double }

    /// Closest known phrase to something that matched nothing, for "did you mean …?".
    /// Compares every window of the heard words against each phrase (character edit distance).
    func suggest(for heard: [String]) -> Suggestion? {
        guard !heard.isEmpty else { return nil }
        var best: Suggestion?
        for e in allEntries {
            let target = e.words.joined(separator: " ")
            for len in Swift.max(1, e.words.count - 1)...(e.words.count + 1) where len <= heard.count {
                for i in 0...(heard.count - len) {
                    let cand = heard[i..<i + len].joined(separator: " ")
                    let d = Matcher.distance(cand, target)
                    let score = 1 - Double(d) / Double(Swift.max(cand.count, target.count))
                    if score > (best?.score ?? 0) { best = Suggestion(command: e.command, phrase: target, score: score) }
                }
            }
        }
        return (best?.score ?? 0) >= 0.5 ? best : nil
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count), cur = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            cur[0] = i
            for j in 1...b.count {
                cur[j] = Swift.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return prev[b.count]
    }
}
