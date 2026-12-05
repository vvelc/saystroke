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
                Picker(L("Mode"), selection: $engine.settings.listenMode) {
                    ForEach(ListenMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(modeHelp).font(.caption).foregroundStyle(.secondary)
                if engine.settings.listenMode != .always {
                    LabeledContent(L("Talk key")) {
                        KeyRecorder(value: $engine.settings.pushToTalkKey, allowMouse: true)
                    }
                    Text(L("The key still reaches the game, so pick one the game doesn't use (F13, or a spare mouse button)."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle(L("Sounds"), isOn: $engine.settings.sounds)
                Text(L("A soft pop when a command runs. With a talk key, a different sound when it didn't understand you."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(L("Game audio")) {
                Toggle(L("Ignore sound from the speakers (echo cancellation)"), isOn: $engine.settings.echoCancellation)
                Text(L("Stops characters in the game from triggering commands when you play without headphones. Uses Apple's voice processing; turn it off if it doesn't hear you well."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section(L("General")) {
                Toggle(L("Open at login"), isOn: $loginItem)
                    .onChange(of: loginItem) { _, on in
                        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                        catch { Log.write("Login item: \(error)"); loginItem = !on }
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
                PermissionRow(title: L("Microphone"), granted: Engine.micGranted, tick: tick)
                PermissionRow(title: L("Speech recognition"), granted: Engine.speechGranted, tick: tick)
                PermissionRow(title: L("Accessibility (to press keys)"), granted: Engine.accessibilityGranted, tick: tick)
            }

            Section {
                LabeledContent("Saystroke", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                Link(L("Source code and help on GitHub"), destination: URL(string: Sharing.repo)!)
                Text(L("Speech is recognized on this Mac; nothing is sent anywhere. Not affiliated with VoiceAttack."))
                    .font(.caption).foregroundStyle(.secondary)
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
    let granted: Bool
    let tick: Int
    var body: some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
            Text(title)
            Spacer()
            if !granted {
                Button(L("Fix…")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")!)
                }
            }
        }
    }
}
