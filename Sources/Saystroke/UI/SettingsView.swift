import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @EnvironmentObject var engine: Engine
    @State private var loginItem = SMAppService.mainApp.status == .enabled
    @State private var tick = 0  // refreshes permission rows
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section(L("Listening")) {
                Picker(selection: $engine.settings.listenMode) {
                    ForEach(ListenMode.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text(L("Mode"))
                    Text(modeHelp)
                }
                .pickerStyle(.segmented)
                if engine.settings.listenMode != .always {
                    LabeledContent {
                        KeyRecorder(value: $engine.settings.pushToTalkKey, allowMouse: true)
                    } label: {
                        Text(L("Talk key"))
                        Text(L("The key still reaches the game, so pick one the game doesn't use (F13, or a spare mouse button)."))
                    }
                }
                Toggle(isOn: $engine.settings.sounds) {
                    Text(L("Sounds"))
                    Text(L("A soft pop when a command runs. With a talk key, a different sound when it didn't understand you."))
                }
            }

            Section(L("Game audio")) {
                Toggle(isOn: $engine.settings.echoCancellation) {
                    Text(L("Ignore sound from the speakers (echo cancellation)"))
                    Text(L("Stops characters in the game from triggering commands when you play without headphones. Uses Apple's voice processing; turn it off if it doesn't hear you well."))
                }
            }

            Section(L("General")) {
                Toggle(L("Open at login"), isOn: $loginItem)
                    .onChange(of: loginItem) { _, on in
                        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                        catch { Log.write("Login item: \(error)"); loginItem = !on }
                    }
                Toggle(isOn: $engine.settings.gameArt) {
                    Text(L("Game artwork from Steam"))
                    Text(L("Finds each profile's cover by the game's name. Only the name is sent to Steam."))
                }
                Toggle(L("Test mode (act in any app)"), isOn: $engine.settings.testMode)
                LabeledContent(L("Profiles folder")) {
                    Button(L("Show in Finder")) { NSWorkspace.shared.open(Store.profilesDir) }
                }
                LabeledContent(L("Log")) {
                    Button(L("Open")) { NSWorkspace.shared.open(Log.url) }
                }
            }

            Section(L("Permissions")) {
                PermissionRow(title: L("Microphone"), symbol: "mic.fill", granted: Engine.micGranted, tick: tick)
                PermissionRow(title: L("Speech recognition"), symbol: "waveform", granted: Engine.speechGranted, tick: tick)
                PermissionRow(title: L("Accessibility (to press keys)"), symbol: "keyboard.fill", granted: Engine.accessibilityGranted, tick: tick)
            }

            Section {
                HStack(spacing: 14) {
                    AppGlyph(size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Saystroke").font(.headline)
                        Text(String(format: L("Version %@"), Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Link(destination: URL(string: Sharing.repo)!) {
                        Label(L("Source code and help on GitHub"), systemImage: "arrow.up.right")
                    }
                }
                .padding(.vertical, 4)
            } footer: {
                Text(L("Speech is recognized on this Mac; nothing is sent anywhere. Not affiliated with VoiceAttack."))
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in tick += 1 }
    }

    private var modeHelp: String {
        switch engine.settings.listenMode {
        case .always: return L("Listens all the time while a game with a profile is in front.")
        case .hold: return L("Only listens while you hold the talk key. Best for voice chat or loud games.")
        case .toggle: return L("Press the talk key once to start listening, again to stop.")
        }
    }
}

struct PermissionRow: View {
    let title: String
    let symbol: String
    let granted: Bool
    let tick: Int
    var body: some View {
        LabeledContent {
            if granted {
                Label(L("Allowed"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button(L("Fix…")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
                }
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(granted ? Color.secondary : Color.orange)
            }
        }
    }
}
