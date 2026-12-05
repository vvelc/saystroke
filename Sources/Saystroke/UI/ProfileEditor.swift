import SwiftUI
import Speech

/// Edits one profile; every change is saved right away.
struct ProfileEditor: View {
    @EnvironmentObject var engine: Engine
    @State var profile: Profile
    @State private var editing: Command?
    @State private var search = ""

    var body: some View {
        Form {
            Section {
                TextField(L("Name"), text: $profile.name)
                LabeledContent(L("Game")) {
                    HStack {
                        TextField("", text: appMatchText, prompt: Text("readyornot, eldenring"))
                            .labelsHidden()
                        RunningAppsMenu { name in
                            if !profile.appMatch.contains(name) { profile.appMatch.append(name) }
                        }
                    }
                }
                Text(L("Saystroke uses this profile when the app in front has one of these words in its name. CrossOver games show up as their .exe name."))
                    .font(.caption).foregroundStyle(.secondary)
                Picker(L("Language"), selection: localeBinding) {
                    ForEach(Locales.all, id: \.self) { id in Text(Locales.name(id)).tag(id) }
                }
                Stepper(value: cooldownBinding, in: 0...5000, step: 100) {
                    LabeledContent(L("Don't repeat a command within"), value: "\(profile.cooldownMs ?? 1200) ms")
                }
                Stepper(value: holdBinding, in: 10...1000, step: 10) {
                    LabeledContent(L("Key hold time"), value: "\(profile.hold) ms")
                }
            } header: {
                HStack {
                    Text(profile.name).font(.title2.weight(.semibold))
                    if engine.activeProfile?.id == profile.id {
                        Text(L("Active")).font(.caption.weight(.semibold))
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(.green.opacity(0.2), in: Capsule())
                    }
                }
            }

            let problems = Validation.problems(in: profile)
            if !problems.isEmpty {
                Section {
                    ForEach(problems, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
            }

            Section {
                ForEach(filtered) { cmd in
                    CommandRow(command: cmd, enabled: enabledBinding(cmd))
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { editing = cmd }
                        .contextMenu {
                            Button(L("Edit…")) { editing = cmd }
                            Button(L("Test in 3 seconds")) { engine.test(cmd, in: profile) }
                            Button(L("Duplicate")) { duplicate(cmd) }
                            Divider()
                            Button(L("Delete"), role: .destructive) { profile.commands.removeAll { $0.id == cmd.id } }
                        }
                }
                .onMove { from, to in if search.isEmpty { profile.commands.move(fromOffsets: from, toOffset: to) } }
            } header: {
                HStack {
                    Text(String(format: L("Commands (%d)"), profile.commands.count))
                    Spacer()
                    TextField(L("Search"), text: $search).textFieldStyle(.roundedBorder).frame(width: 160)
                    Button {
                        let c = Command(phrases: [""], steps: [Step(key: "Z")])
                        profile.commands.append(c)
                        editing = c
                    } label: { Label(L("New command"), systemImage: "plus") }
                }
            } footer: {
                Text(L("Double-click a command to edit it. Say the team first to chain commands: “red team stack up”."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: profile) { _, new in engine.save(new) }
        .sheet(item: $editing) { cmd in
            CommandEditor(command: cmd, profile: profile) { result in
                if let result, let i = profile.commands.firstIndex(where: { $0.id == result.id }) {
                    profile.commands[i] = result
                }
                // A new command left without a phrase is dropped.
                profile.commands.removeAll { $0.phrases.allSatisfy { Matcher.words($0).isEmpty } }
                editing = nil
            }
        }
    }

    private var filtered: [Command] {
        guard !search.isEmpty else { return profile.commands }
        return profile.commands.filter { $0.phrases.joined(separator: " ").localizedCaseInsensitiveContains(search) }
    }

    private func duplicate(_ cmd: Command) {
        var c = cmd; c.id = UUID()
        c.phrases = c.phrases.map { $0 + " 2" }
        profile.commands.append(c)
        editing = c
    }

    private func enabledBinding(_ cmd: Command) -> Binding<Bool> {
        Binding(get: { cmd.isEnabled }, set: { on in
            if let i = profile.commands.firstIndex(where: { $0.id == cmd.id }) {
                profile.commands[i].disabled = on ? nil : true
            }
        })
    }
    private var appMatchText: Binding<String> {
        Binding(get: { profile.appMatch.joined(separator: ", ") },
                set: { profile.appMatch = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } })
    }
    private var localeBinding: Binding<String> {
        Binding(get: { profile.localeID }, set: { profile.locale = $0 })
    }
    private var cooldownBinding: Binding<Int> {
        Binding(get: { profile.cooldownMs ?? 1200 }, set: { profile.cooldownMs = $0 })
    }
    private var holdBinding: Binding<Int> {
        Binding(get: { profile.hold }, set: { profile.defaultHoldMs = $0 })
    }
}

struct CommandRow: View {
    let command: Command
    @Binding var enabled: Bool
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Toggle("", isOn: $enabled).labelsHidden().toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("“\(command.title)”").font(.body.weight(.medium))
                    if command.phrases.count > 1 {
                        Text("+\(command.phrases.count - 1)")
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .help(command.phrases.dropFirst().joined(separator: ", "))
                    }
                }
                Text(command.summary).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                if let note = command.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            .opacity(enabled ? 1 : 0.45)
        }
        .padding(.vertical, 2)
    }
}

/// Lists running apps so the user can pick the game instead of typing its name.
struct RunningAppsMenu: View {
    let pick: (String) -> Void
    var body: some View {
        Menu {
            ForEach(apps, id: \.self) { name in Button(name) { pick(Self.matchWord(name)) } }
        } label: { Label(L("Pick running app"), systemImage: "app.badge") }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(L("Open the game first, then pick it here"))
    }
    private var apps: [String] {
        let names = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap(\.localizedName)
        return Array(Set(names)).sorted()
    }
    /// "ReadyOrNotSteam-Win64-Shipping.exe" → "readyornot"; normal apps keep their name.
    static func matchWord(_ name: String) -> String {
        var n = name.lowercased()
        if n.hasSuffix(".exe") { n.removeLast(4) }
        for junk in ["-win64-shipping", "-win32-shipping", "-shipping", "steam", "_x64", "64"] {
            n = n.replacingOccurrences(of: junk, with: "")
        }
        n = n.trimmingCharacters(in: CharacterSet(charactersIn: "-_ ."))
        return n.isEmpty ? name : n
    }
}

enum Locales {
    /// Languages with on-device recognition (checked live), English and Spanish first.
    static let all: [String] = {
        let ids = SFSpeechRecognizer.supportedLocales().map { $0.identifier.replacingOccurrences(of: "_", with: "-") }
        let onDevice = ids.filter { SFSpeechRecognizer(locale: Locale(identifier: $0))?.supportsOnDeviceRecognition == true }
        let preferred = ["en-US", "en-GB", "es-ES", "es-MX", "es-US"]
        let rest = onDevice.filter { !preferred.contains($0) }.sorted { name($0) < name($1) }
        return preferred.filter { onDevice.contains($0) || ids.isEmpty } + rest
    }()

    static func name(_ id: String) -> String {
        Locale.current.localizedString(forIdentifier: id) ?? id
    }
}
