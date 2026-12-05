import SwiftUI
import AppKit

/// A button that records the next key (or mouse button, if allowed) the user presses.
struct KeyRecorder: View {
    @Binding var value: String
    var allowMouse = false
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? L("Press a key…") : display)
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .frame(minWidth: 90)
                    .padding(.vertical, 2)
            }
            .buttonStyle(.bordered)
            .tint(recording ? .brand : nil)
            .help(L("Click, then press the key"))

            Menu {
                Section(L("Function keys")) {
                    ForEach(1...12, id: \.self) { n in Button("F\(n)") { value = "F\(n)" } }
                }
                Section(L("Numbers")) {
                    ForEach(0...9, id: \.self) { n in Button("\(n)") { value = "\(n)" } }
                }
                if allowMouse {
                    Section(L("Mouse")) {
                        ForEach(MouseButtons.all, id: \.self) { m in
                            Button(MouseButtons.display(m)) { value = m }
                        }
                    }
                }
            } label: { Image(systemName: "chevron.down") }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .onDisappear(perform: stop)
    }

    private var display: String {
        MouseButtons.button(value) != nil ? MouseButtons.display(value) : KeyCodes.display(value)
    }

    private func start() {
        recording = true
        var mask: NSEvent.EventTypeMask = [.keyDown, .flagsChanged]
        if allowMouse { mask.formUnion([.otherMouseDown]) }
        monitor = NSEvent.addLocalMonitorForEvents(matching: mask) { e in
            switch e.type {
            case .otherMouseDown:
                if let n = MouseButtons.name(forButtonNumber: e.buttonNumber) { value = n }
            case .flagsChanged:
                guard let n = KeyCodes.name(for: e.keyCode) else { return e }
                value = n
            default:
                if let n = KeyCodes.name(for: e.keyCode) { value = n }
            }
            stop()
            return nil  // swallow the key so it doesn't type into the window
        }
    }

    private func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        recording = false
    }
}
