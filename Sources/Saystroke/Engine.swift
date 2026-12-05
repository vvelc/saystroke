import AppKit
import AVFoundation
import Speech
import Combine

/// Phrase heard while a game was in front that matched no command.
struct Miss: Identifiable {
    let id = UUID()
    let text: String
    let profileID: String
    let suggestion: Matcher.Suggestion?
}

/// The heart of the app: picks the profile for the game in front, listens, matches, fires.
final class Engine: ObservableObject {
    @Published var settings: AppSettings { didSet { if settings != oldValue { settingsChanged(oldValue) } } }
    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var profileErrors: [String] = []
    @Published private(set) var activeProfile: Profile?
    @Published private(set) var frontmost = ""
    @Published private(set) var listening = false
    @Published private(set) var gateOpen = true
    @Published private(set) var status = L("Starting…")
    @Published private(set) var lastHeard = ""
    @Published private(set) var lastFired = ""
    @Published private(set) var misses: [Miss] = []

    private let listener = SpeechListener()
    private let ptt = PushToTalk()
    private var matcher = Matcher(commands: [])
    private var listenerKey = ""  // locale + phrases the listener was started with
    private var gateClose: DispatchWorkItem?

    // Matching state for the current recognition segment.
    private var currentGen = -1
    private var consumed = 0
    private var consumedWords: [String] = []
    private var pending: DispatchWorkItem?
    private var lastFireTime: [String: Date] = [:]
    private var segmentWords: [String] = []
    private var segmentMatched = false
    private var segmentEnd: DispatchWorkItem?

    init() {
        settings = Store.loadSettings()
        listener.onText = { [weak self] text, gen in self?.handle(text: text, gen: gen) }
        listener.onStatus = { [weak self] s in self?.status = s }
        ptt.onPress = { [weak self] in self?.pttPressed() }
        ptt.onRelease = { [weak self] in self?.pttReleased() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        reloadProfiles()
    }

    // MARK: permissions

    static var micGranted: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var speechGranted: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }
    static var accessibilityGranted: Bool { Injector.hasAccess() }
    static var allPermissions: Bool { micGranted && speechGranted && accessibilityGranted }

    // MARK: profiles

    func reloadProfiles() {
        let (p, errors) = Store.loadProfiles()
        profiles = p
        profileErrors = errors
        errors.forEach { Log.write("Profile error: \($0)") }
        Log.write("Profiles: \(p.map { "\($0.name) [\($0.appMatch.joined(separator: ","))]" }.joined(separator: "; "))")
        listenerKey = ""  // force the listener to pick up phrase changes
        refresh()
    }

    func save(_ p: Profile) {
        do { try Store.save(p) } catch { Log.write("Could not save \(p.id): \(error)") }
        if let i = profiles.firstIndex(where: { $0.id == p.id }) { profiles[i] = p } else { profiles.append(p) }
        listenerKey = ""
        refresh()
    }

    func delete(_ p: Profile) {
        Store.delete(p)
        reloadProfiles()
    }

    func addAlias(_ miss: Miss) {
        guard let sug = miss.suggestion, var p = profiles.first(where: { $0.id == miss.profileID }) else { return }
        let active = p.commands.indices.filter { p.commands[$0].isEnabled }
        guard sug.command < active.count else { return }
        let i = active[sug.command]
        if !p.commands[i].phrases.contains(miss.text) { p.commands[i].phrases.append(miss.text) }
        save(p)
        misses.removeAll { $0.id == miss.id }
        Log.write("Alias added: \"\(miss.text)\" = \"\(p.commands[i].title)\" in \(p.id)")
    }

    // MARK: state

    /// Re-evaluates which profile applies and whether we should be listening.
    func refresh() {
        let front = NSWorkspace.shared.frontmostApplication
        frontmost = [front?.localizedName, front?.executableURL?.lastPathComponent, front?.bundleIdentifier]
            .compactMap { $0 }.joined(separator: " | ")
        let ownApp = front?.bundleIdentifier == Bundle.main.bundleIdentifier
        var profile = profiles.first { $0.matches(frontmost) }
        if profile == nil && settings.testMode { profile = activeProfile ?? profiles.first }
        if ownApp && profile == nil { profile = activeProfile }  // keep it while editing
        if profile?.id != activeProfile?.id || profile != activeProfile {
            activeProfile = profile
            matcher = Matcher(commands: profile?.activeCommands ?? [])
            if let profile { Log.write("Active profile: \(profile.name) (front: \(frontmost))") }
        }
        updateListening()
    }

    private func updateListening() {
        let shouldListen = settings.enabled && activeProfile != nil && Engine.micGranted && Engine.speechGranted
        guard shouldListen, let p = activeProfile else {
            if listener.running { listener.stop(); Log.write("Microphone off") }
            listening = false
            listenerKey = ""
            ptt.stop()
            status = !settings.enabled ? L("Off")
                : (!Engine.micGranted || !Engine.speechGranted) ? L("Missing permissions")
                : L("Waiting for a game with a profile")
            return
        }
        let key = "\(p.localeID)|\(settings.echoCancellation)|\(p.activeCommands.flatMap(\.phrases))"
        if key != listenerKey || !listener.running {
            do {
                try listener.start(localeID: p.localeID, contextual: p.activeCommands.flatMap(\.phrases),
                                   restartSeconds: Double(settings.restartSeconds),
                                   echoCancellation: settings.echoCancellation)
                listenerKey = key
            } catch {
                status = String(format: L("Could not open the microphone: %@"), error.localizedDescription)
                Log.write(status)
                listening = false
                return
            }
        }
        listening = true
        switch settings.listenMode {
        case .always:
            ptt.stop(); gateOpen = true
            status = String(format: L("Listening — %@"), p.name)
        case .hold, .toggle:
            ptt.start(trigger: settings.pushToTalkKey)
            if settings.listenMode == .hold { gateOpen = false }
            status = String(format: L("%@ — %@ to talk"), p.name, MouseButtons.button(settings.pushToTalkKey) != nil
                            ? MouseButtons.display(settings.pushToTalkKey) : KeyCodes.display(settings.pushToTalkKey))
        }
    }

    private func settingsChanged(_ old: AppSettings) {
        Store.save(settings)
        if old.echoCancellation != settings.echoCancellation { listenerKey = "" }
        if old.listenMode != settings.listenMode || old.pushToTalkKey != settings.pushToTalkKey { gateOpen = true }
        refresh()
    }

    // MARK: push-to-talk

    private func pttPressed() {
        gateClose?.cancel()
        switch settings.listenMode {
        case .hold:
            listener.restartTask()  // fresh transcript for this utterance
            gateOpen = true
        case .toggle:
            gateOpen.toggle()
            if gateOpen { listener.restartTask() }
            Log.write("Listening toggled \(gateOpen ? "on" : "off")")
        case .always: break
        }
    }

    private func pttReleased() {
        guard settings.listenMode == .hold else { return }
        // Recognition lags behind speech; keep the gate open a moment after release.
        let item = DispatchWorkItem { [weak self] in
            self?.finishSegment(); self?.gateOpen = false
        }
        gateClose = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: item)
    }

    // MARK: matching

    private var simulatedGen = -2
    func simulate(_ text: String) {
        simulatedGen -= 1  // each simulated phrase is its own segment
        handle(text: text, gen: simulatedGen, simulated: true)
    }

    private func handle(text: String, gen: Int, simulated: Bool = false) {
        guard gateOpen || simulated else { return }
        if gen != currentGen {
            finishSegment()
            currentGen = gen; consumed = 0; consumedWords = []
        }
        pending?.cancel(); pending = nil
        let w = Matcher.words(text)
        if !w.isEmpty && text != lastHeard {
            lastHeard = text
            if settings.testMode { Log.write("heard[\(gen)]: \(text)") }
        }
        // A new segment after a pause, or revised words: rescan. Cooldown prevents double fires.
        if consumed > w.count || Array(w.prefix(consumed)) != consumedWords { consumed = 0 }

        while let hit = matcher.find(in: w, from: consumed) {
            if hit.ambiguous {
                // Wait briefly in case a longer phrase is still being spoken ("fall in" / "fall in target").
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.currentGen == gen else { return }
                    self.fire(hit.command); self.consumed = hit.end; self.segmentMatched = true
                    self.consumedWords = Array(w.prefix(hit.end))
                }
                pending = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: item)
                break
            }
            fire(hit.command)
            consumed = hit.end
            segmentMatched = true
        }
        consumedWords = Array(w.prefix(consumed))
        segmentWords = w
        segmentEnd?.cancel()
        let end = DispatchWorkItem { [weak self] in self?.finishSegment() }
        segmentEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: end)
        if w.count > 40 { listener.restartTask() }  // long transcripts slow the recognizer
    }

    private func finishSegment() {
        segmentEnd?.cancel(); segmentEnd = nil
        defer { segmentWords = []; segmentMatched = false }
        let leftover = Array(segmentWords.dropFirst(min(consumed, segmentWords.count)))
        guard !leftover.isEmpty, !segmentMatched || leftover.count >= 2, let p = activeProfile,
              p.matches(frontmost) || settings.testMode else { return }
        let text = leftover.joined(separator: " ")
        let sug = matcher.suggest(for: leftover)
        Log.write("MISS \"\(text)\"" + (sug.map { " → \"\($0.phrase)\"? (\(Int($0.score * 100))%)" } ?? ""))
        // Listening all the time, a phrase close to no command is almost always the game or a
        // video talking, not the player: keep it in the log, out of the menu.
        if settings.listenMode == .always && sug == nil { return }
        misses.removeAll { $0.text == text && $0.profileID == p.id }
        misses.insert(Miss(text: text, profileID: p.id, suggestion: sug), at: 0)
        if misses.count > 8 { misses.removeLast() }
        // With push-to-talk the miss is surely the player: tell them.
        if settings.sounds && settings.listenMode != .always { play("Funk") }
    }

    private func fire(_ index: Int) {
        guard settings.enabled, let p = activeProfile else { return }
        let cmds = p.activeCommands
        guard index < cmds.count else { return }
        let cmd = cmds[index]
        let key = "\(p.id)#\(index)"
        if let t = lastFireTime[key], Date().timeIntervalSince(t) < p.cooldown { return }
        guard p.matches(frontmost) || settings.testMode else {
            Log.write("Heard \"\(cmd.title)\" but the app in front is [\(frontmost)]: ignored")
            return
        }
        lastFireTime[key] = Date()
        lastFired = cmd.title
        Log.write("FIRE \"\(cmd.title)\" in [\(frontmost)]")
        Injector.run(cmd.steps, defaultHold: p.hold)
        if settings.sounds { play("Pop") }
    }

    /// Runs a command's steps after a countdown, so the user can switch to the game.
    func test(_ cmd: Command, in p: Profile, delay: Double = 3) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            Log.write("TEST \"\(cmd.title)\" in [\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")]")
            Injector.run(cmd.steps, defaultHold: p.hold)
            if self.settings.sounds { self.play("Pop") }
        }
    }

    private func play(_ name: String) {
        guard let s = NSSound(named: NSSound.Name(name))?.copy() as? NSSound else { return }
        s.volume = 0.35
        s.play()
    }
}
