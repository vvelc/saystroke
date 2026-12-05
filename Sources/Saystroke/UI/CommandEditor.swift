import SwiftUI

/// Sheet to edit one command: what you say, and what it presses.
struct CommandEditor: View {
    @EnvironmentObject var engine: Engine
    @State var command: Command
    let profile: Profile
    let done: (Command?) -> Void
    @State private var steps: [EditableStep] = []

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(command.phrases.indices, id: \.self) { i in
                        HStack {
                            TextField(i == 0 ? L("Phrase") : L("Another way to say it"),
                                      text: $command.phrases[i], prompt: Text(i == 0 ? "stack up" : "stock up"))
                            if command.phrases.count > 1 {
                                Button { command.phrases.remove(at: i) } label: { Image(systemName: "minus.circle") }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                    Button { command.phrases.append("") } label: { Label(L("Add another way to say it"), systemImage: "plus") }
                        .buttonStyle(.borderless)
                } header: {
                    Text(L("When you say"))
                } footer: {
                    Text(L("Short phrases in the profile's language work best. Add the ways the recognizer mishears it."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section {
                    ForEach($steps) { $step in
                        StepRow(step: $step, defaultHold: profile.hold) {
                            steps.removeAll { $0.id == step.id }
                        }
                    }
                    .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
                    Menu {
                        ForEach(Step.Kind.allCases) { k in
                            Button(k.label) { steps.append(EditableStep(step: Step.make(k))) }
                        }
                    } label: { Label(L("Add step"), systemImage: "plus") }
                    .menuStyle(.borderlessButton).fixedSize()
                } header: {
                    Text(L("Saystroke does"))
                } footer: {
                    Text(L("Drag to reorder. Menus usually need a short wait (200–250 ms) between steps."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section(L("Note")) {
                    TextField(L("Optional: when to use it"), text: Binding(
                        get: { command.note ?? "" }, set: { command.note = $0.isEmpty ? nil : $0 }), axis: .vertical)
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Button {
                    var c = command; c.steps = steps.map(\.step)
                    engine.test(c, in: profile)
                } label: { Label(L("Test in 3 seconds"), systemImage: "play.circle") }
                .help(L("Switch to the game: the steps run 3 seconds after you click."))
                Spacer()
                Button(L("Cancel")) { done(nil) }.keyboardShortcut(.cancelAction)
                Button(L("Done")) {
                    var c = command
                    c.phrases = c.phrases.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    c.steps = steps.map(\.step)
                    done(c)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(command.phrases.allSatisfy { Matcher.words($0).isEmpty } || steps.isEmpty)
            }
            .padding(14)
        }
        .frame(width: 560, height: 600)
        .onAppear { steps = command.steps.map { EditableStep(step: $0) } }
    }
}

struct EditableStep: Identifiable {
    let id = UUID()
    var step: Step
}

struct StepRow: View {
    @Binding var step: EditableStep
    let defaultHold: Int
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            Picker("", selection: kind) {
                ForEach(Step.Kind.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden().frame(width: 150)

            switch step.step.kind {
            case .tap, .down, .up:
                KeyRecorder(value: keyBinding)
                if step.step.kind == .tap { holdField }
            case .wait:
                msField(Binding(get: { step.step.waitMs ?? 250 }, set: { step.step.waitMs = $0 }))
            case .mouse:
                Picker("", selection: Binding(get: { step.step.mouse ?? "middle" }, set: { step.step.mouse = $0 })) {
                    ForEach(MouseButtons.all, id: \.self) { Text(MouseButtons.display($0)).tag($0) }
                }
                .labelsHidden().frame(width: 150)
                holdField
            }
            Spacer()
            Button(action: remove) { Image(systemName: "trash") }.buttonStyle(.borderless)
        }
    }

    private var kind: Binding<Step.Kind> {
        Binding(get: { step.step.kind }, set: { k in
            let key = step.step.keyName ?? "Z"
            step.step = Step.make(k, key: key)
        })
    }
    private var keyBinding: Binding<String> {
        Binding(get: { step.step.keyName ?? "" }, set: { step.step.keyName = $0 })
    }
    private var holdField: some View {
        HStack(spacing: 4) {
            Text(L("hold")).foregroundStyle(.secondary)
            msField(Binding(get: { step.step.holdMs ?? defaultHold },
                            set: { step.step.holdMs = $0 == defaultHold ? nil : $0 }))
        }
    }
    private func msField(_ value: Binding<Int>) -> some View {
        HStack(spacing: 2) {
            TextField("", value: value, format: .number).frame(width: 56).multilineTextAlignment(.trailing)
            Text("ms").foregroundStyle(.secondary)
        }
    }
}
