import SwiftUI
import AVFoundation
import Speech

/// First-run setup: one permission per page, each explained, detected live.
struct OnboardingView: View {
    @EnvironmentObject var engine: Engine
    let onFinish: () -> Void

    enum Page: Int, CaseIterable { case welcome, microphone, speech, accessibility, listening, done }
    static var debugStartPage = 0
    @State private var page: Page = Page(rawValue: OnboardingView.debugStartPage) ?? .welcome
    @State private var forward = true
    @State private var mic = Engine.micGranted
    @State private var speech = Engine.speechGranted
    @State private var ax = Engine.accessibilityGranted
    private let timer = Timer.publish(every: 0.7, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.brand.opacity(0.20), Color.clear, Color(red: 0.85, green: 0.16, blue: 0.36).opacity(0.10)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                progress.padding(.top, 34)
                Group {
                    switch page {
                    case .welcome: welcome
                    case .microphone:
                        PermissionPage(symbol: "mic.fill", color: .red, title: L("Let Saystroke hear you"),
                                       text: L("Saystroke listens for your commands while a game with a profile is in front. The microphone turns off when you leave the game."),
                                       granted: mic, action: L("Allow microphone"), perform: askMic)
                    case .speech:
                        PermissionPage(symbol: "waveform", color: .blue, title: L("Understand what you say"),
                                       text: L("Your Mac turns speech into text on the device. Nothing you say leaves this computer."),
                                       granted: speech, action: L("Allow speech recognition"), perform: askSpeech)
                    case .accessibility:
                        PermissionPage(symbol: "keyboard.fill", color: .orange, title: L("Press keys for you"),
                                       text: L("To send keys and clicks to the game, macOS needs Saystroke turned on in Privacy & Security → Accessibility. Saystroke only presses keys you defined in a profile, and only in that game."),
                                       granted: ax, action: L("Open Accessibility settings"), perform: askAX,
                                       hint: ax ? nil : L("Turn on the switch next to Saystroke, then come back here."))
                    case .listening: listening
                    case .done: done
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 56)
                footer.padding(.horizontal, 28).padding(.bottom, 24)
            }
        }
        .frame(width: 620, height: 500)
        .tint(.brand)
        .onReceive(timer) { _ in
            mic = Engine.micGranted; speech = Engine.speechGranted; ax = Engine.accessibilityGranted
        }
    }

    // MARK: pages

    private var welcome: some View {
        VStack(spacing: 18) {
            AppGlyph(size: 96)
            Text(L("Talk to your games")).font(.system(size: 34, weight: .bold, design: .rounded))
            Text(L("Say “red team, stack up” and Saystroke presses the keys for you. Free, open source, and it works with Windows games in CrossOver."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                Bullet(symbol: "lock.shield", text: L("Recognized on your Mac. Nothing is uploaded."))
                Bullet(symbol: "gamecontroller", text: L("A profile per game, switched automatically."))
                Bullet(symbol: "person.3", text: L("Ready-made profiles from the community."))
            }
            .padding(.top, 6)
        }
    }

    private var listening: some View {
        VStack(spacing: 16) {
            IconBadge(symbol: "ear.fill", color: .green)
            Text(L("When should it listen?")).font(.system(size: 26, weight: .bold, design: .rounded))
            VStack(spacing: 10) {
                ModeCard(mode: .always, selected: engine.settings.listenMode == .always,
                         detail: L("Simplest. Best with headphones.")) { engine.settings.listenMode = .always }
                ModeCard(mode: .hold, selected: engine.settings.listenMode == .hold,
                         detail: L("Hold a key or mouse button while you speak. Never mistakes chat or game voices for commands.")) {
                    engine.settings.listenMode = .hold
                }
            }
            if engine.settings.listenMode == .hold {
                HStack {
                    Text(L("Talk key")).foregroundStyle(.secondary)
                    KeyRecorder(value: $engine.settings.pushToTalkKey, allowMouse: true)
                }
            }
            Text(L("You can change this any time from the menu bar."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var done: some View {
        VStack(spacing: 16) {
            IconBadge(symbol: "checkmark", color: .green)
            Text(L("You're set")).font(.system(size: 30, weight: .bold, design: .rounded))
            Text(L("Saystroke lives in the menu bar. Open a game that has a profile and start talking."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            if let p = engine.profiles.first {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(format: L("Try it in %@:"), p.name)).font(.headline)
                    ForEach(p.activeCommands.prefix(3)) { c in
                        Text("“\(c.title)”  →  \(c.summary)").font(.callout.monospaced())
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: chrome

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(Page.allCases, id: \.self) { p in
                Capsule().fill(p.rawValue <= page.rawValue ? Color.brand : Color.secondary.opacity(0.25))
                    .frame(width: p == page ? 22 : 7, height: 7)
            }
        }
        .animation(.spring(duration: 0.35), value: page)
    }

    private var footer: some View {
        HStack {
            if page != .welcome && page != .done {
                Button(L("Back")) { go(-1) }.buttonStyle(.borderless)
            }
            Spacer()
            if [.microphone, .speech, .accessibility].contains(page) && !currentGranted {
                Button(L("Skip for now")) { go(1) }.buttonStyle(.borderless).foregroundStyle(.secondary)
            }
            Button {
                if page == .done { finish() } else { go(1) }
            } label: {
                Text(page == .welcome ? L("Get started") : page == .done ? L("Open Saystroke") : L("Continue"))
                    .frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled([.microphone, .speech, .accessibility].contains(page) && !currentGranted)
        }
    }

    private var currentGranted: Bool {
        switch page {
        case .microphone: return mic
        case .speech: return speech
        case .accessibility: return ax
        default: return true
        }
    }

    private func go(_ delta: Int) {
        forward = delta > 0
        withAnimation(.spring(duration: 0.45)) {
            page = Page(rawValue: page.rawValue + delta) ?? page
        }
    }

    private func finish() {
        engine.settings.onboardingDone = true
        engine.refresh()
        onFinish()
    }

    // MARK: requests

    private func askMic() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { mic = ok } }
        default:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        }
    }
    private func askSpeech() {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            SFSpeechRecognizer.requestAuthorization { s in DispatchQueue.main.async { speech = s == .authorized } }
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")!)
        }
    }
    private func askAX() {
        Injector.requestAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

// MARK: pieces

struct PermissionPage: View {
    let symbol: String, color: Color, title: String, text: String
    let granted: Bool, action: String, perform: () -> Void
    var hint: String? = nil

    var body: some View {
        VStack(spacing: 16) {
            IconBadge(symbol: granted ? "checkmark" : symbol, color: granted ? .green : color)
                .animation(.spring(duration: 0.4), value: granted)
            Text(title).font(.system(size: 28, weight: .bold, design: .rounded))
            Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if granted {
                Label(L("Done"), systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.headline)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Button(action: perform) { Text(action).frame(minWidth: 220) }
                    .buttonStyle(.borderedProminent).tint(color).controlSize(.large)
                if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .animation(.spring(duration: 0.4), value: granted)
    }
}

struct IconBadge: View {
    let symbol: String, color: Color
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                .frame(width: 84, height: 84)
                .shadow(color: color.opacity(0.35), radius: 14, y: 6)
            Image(systemName: symbol).font(.system(size: 38, weight: .semibold)).foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }
    }
}

/// The app's mark: a speech waveform turning into a key.
struct AppGlyph: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.45, blue: 0.20), Color(red: 0.85, green: 0.16, blue: 0.36)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.2), radius: size * 0.1, y: size * 0.05)
            Image(systemName: "waveform").font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

struct Bullet: View {
    let symbol: String, text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 22).foregroundStyle(.tint)
            Text(text)
        }
    }
}

struct ModeCard: View {
    let mode: ListenMode, selected: Bool, detail: String, pick: () -> Void
    var body: some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.brand : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.label).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(12)
            .background(.background.opacity(selected ? 0.8 : 0.4), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.brand : .clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
