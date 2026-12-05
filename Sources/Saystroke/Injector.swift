import Foundation
import CoreGraphics
import ApplicationServices

enum Injector {
    private static let queue = DispatchQueue(label: "saystroke.injector")
    private static let source = CGEventSource(stateID: .hidSystemState)

    static func hasAccess() -> Bool { AXIsProcessTrusted() }

    /// Shows the system prompt (once per launch at most; macOS ignores repeats anyway).
    static func requestAccess() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    /// Runs the steps in order on a background queue (holds and waits block that queue only).
    static func run(_ steps: [Step], defaultHold: Int) {
        queue.async {
            for s in steps {
                let hold = UInt32(max(0, s.holdMs ?? defaultHold)) * 1000
                if let ms = s.waitMs { usleep(UInt32(max(0, ms)) * 1000) }
                if let k = s.key {
                    guard let code = KeyCodes.code(k) else { Log.write("Unknown key: \(k)"); continue }
                    postKey(code, down: true); usleep(hold); postKey(code, down: false)
                }
                if let k = s.down, let code = KeyCodes.code(k) { postKey(code, down: true) }
                if let k = s.up, let code = KeyCodes.code(k) { postKey(code, down: false) }
                if let m = s.mouse { click(m, hold: hold) }
            }
        }
    }

    private static func postKey(_ code: CGKeyCode, down: Bool) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        if !KeyCodes.isModifier(code) { e.flags = [] }  // don't inherit modifiers held by the user
        e.post(tap: .cghidEventTap)
    }

    private static func click(_ name: String, hold: UInt32) {
        guard let (btn, number) = MouseButtons.button(name) else { return }
        let loc = CGEvent(source: nil)?.location ?? .zero
        let (downT, upT): (CGEventType, CGEventType)
        switch btn {
        case .left: (downT, upT) = (.leftMouseDown, .leftMouseUp)
        case .right: (downT, upT) = (.rightMouseDown, .rightMouseUp)
        default: (downT, upT) = (.otherMouseDown, .otherMouseUp)
        }
        for (type, wait) in [(downT, hold), (upT, UInt32(0))] {
            guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: loc,
                                  mouseButton: btn) else { continue }
            e.setIntegerValueField(.mouseEventButtonNumber, value: Int64(number))
            e.post(tap: .cghidEventTap)
            if wait > 0 { usleep(wait) }
        }
    }
}

enum MouseButtons {
    static let all = ["left", "right", "middle", "button4", "button5"]

    /// CGMouseButton plus the raw button number (0 left, 1 right, 2 middle, 3/4 side buttons).
    static func button(_ name: String) -> (CGMouseButton, Int)? {
        switch name.lowercased() {
        case "left": return (.left, 0)
        case "right": return (.right, 1)
        case "middle": return (.center, 2)
        case "button4", "back": return (CGMouseButton(rawValue: 3)!, 3)
        case "button5", "forward": return (CGMouseButton(rawValue: 4)!, 4)
        default: return nil
        }
    }

    static func name(forButtonNumber n: Int) -> String? {
        switch n {
        case 0: return "left"; case 1: return "right"; case 2: return "middle"
        case 3: return "button4"; case 4: return "button5"
        default: return nil
        }
    }

    static func display(_ name: String) -> String {
        switch name.lowercased() {
        case "left": return L("Left click")
        case "right": return L("Right click")
        case "middle": return L("Middle click")
        case "button4", "back": return L("Mouse button 4")
        case "button5", "forward": return L("Mouse button 5")
        default: return name
        }
    }
}

enum KeyCodes {
    static func isModifier(_ c: CGKeyCode) -> Bool { (0x36...0x3E).contains(c) }

    static func code(_ name: String) -> CGKeyCode? { table[name.lowercased()] }

    /// Canonical name for a key code (what the key recorder saves).
    static func name(for code: CGKeyCode) -> String? {
        if let n = preferredNames[code] { return n }
        return table.filter { $0.value == code }.map(\.key).sorted { $0.count < $1.count }.first?.uppercased()
    }

    /// Pretty name for previews: "F7", "Space", "⇧ Shift", "1".
    static func display(_ name: String) -> String {
        let n = name.lowercased()
        if let pretty = prettyNames[n] { return pretty }
        return name.count <= 3 ? name.uppercased() : name.capitalized
    }

    private static let prettyNames: [String: String] = [
        "space": "Space", "return": "Return", "enter": "Return", "tab": "Tab", "escape": "Esc", "esc": "Esc",
        "backspace": "⌫", "delete": "⌫", "forwarddelete": "⌦", "shift": "⇧ Shift", "rshift": "⇧ Right Shift",
        "ctrl": "⌃ Control", "control": "⌃ Control", "rctrl": "⌃ Right Control",
        "option": "⌥ Option", "alt": "⌥ Option", "roption": "⌥ Right Option",
        "cmd": "⌘ Command", "command": "⌘ Command", "capslock": "⇪ Caps Lock",
        "left": "←", "right": "→", "up": "↑", "down": "↓",
        "pageup": "Page Up", "pagedown": "Page Down", "home": "Home", "end": "End",
    ]

    private static let preferredNames: [CGKeyCode: String] = [
        0x24: "Return", 0x30: "Tab", 0x31: "Space", 0x33: "Backspace", 0x35: "Escape",
        0x37: "Cmd", 0x38: "Shift", 0x39: "CapsLock", 0x3A: "Option", 0x3B: "Ctrl",
        0x3C: "RShift", 0x3D: "ROption", 0x3E: "RCtrl",
        0x7B: "Left", 0x7C: "Right", 0x7D: "Down", 0x7E: "Up",
        0x73: "Home", 0x77: "End", 0x74: "PageUp", 0x79: "PageDown", 0x75: "ForwardDelete",
    ]

    // macOS virtual key codes (ANSI layout). tools/validate_profiles.py reads this table.
    static let table: [String: CGKeyCode] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
        "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
        "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "=": 0x18,
        "9": 0x19, "7": 0x1A, "-": 0x1B, "8": 0x1C, "0": 0x1D, "]": 0x1E, "o": 0x1F, "u": 0x20,
        "[": 0x21, "i": 0x22, "p": 0x23, "return": 0x24, "enter": 0x24, "l": 0x25, "j": 0x26,
        "'": 0x27, "k": 0x28, ";": 0x29, "\\": 0x2A, ",": 0x2B, "/": 0x2C, "n": 0x2D, "m": 0x2E,
        ".": 0x2F, "tab": 0x30, "space": 0x31, "`": 0x32, "backspace": 0x33, "delete": 0x33,
        "escape": 0x35, "esc": 0x35,
        "cmd": 0x37, "command": 0x37, "shift": 0x38, "capslock": 0x39, "option": 0x3A, "alt": 0x3A,
        "ctrl": 0x3B, "control": 0x3B, "rshift": 0x3C, "roption": 0x3D, "rctrl": 0x3E,
        "f1": 0x7A, "f2": 0x78, "f3": 0x63, "f4": 0x76, "f5": 0x60, "f6": 0x61, "f7": 0x62,
        "f8": 0x64, "f9": 0x65, "f10": 0x6D, "f11": 0x67, "f12": 0x6F, "f13": 0x69, "f14": 0x6B,
        "f15": 0x71, "f16": 0x6A, "f17": 0x40, "f18": 0x4F, "f19": 0x50, "f20": 0x5A,
        "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
        "home": 0x73, "end": 0x77, "pageup": 0x74, "pagedown": 0x79, "forwarddelete": 0x75,
        "kp0": 0x52, "kp1": 0x53, "kp2": 0x54, "kp3": 0x55, "kp4": 0x56, "kp5": 0x57,
        "kp6": 0x58, "kp7": 0x59, "kp8": 0x5B, "kp9": 0x5C,
    ]
}
