import AppKit

/// Watches one key or mouse button anywhere in the system (needs Accessibility for keys).
/// The event still reaches the game, so pick a key the game doesn't use (F13, mouse button 4…).
final class PushToTalk {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?

    private var monitors: [Any] = []
    private var keyCode: CGKeyCode?
    private var mouseButton: Int?
    private var isDown = false

    func start(trigger: String) {
        stop()
        if let (_, n) = MouseButtons.button(trigger) {
            mouseButton = n
        } else if let code = KeyCodes.code(trigger) {
            keyCode = code
        } else {
            Log.write("Push-to-talk: unknown trigger \(trigger)")
            return
        }
        let mask: NSEvent.EventTypeMask = [.keyDown, .keyUp, .flagsChanged,
                                           .otherMouseDown, .otherMouseUp,
                                           .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e) }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.handle(e); return e
        }) {
            monitors.append(l)
        }
        Log.write("Push-to-talk on \(trigger)")
    }

    func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        keyCode = nil; mouseButton = nil
        if isDown { isDown = false; onRelease?() }
    }

    private func handle(_ e: NSEvent) {
        var pressed: Bool?
        switch e.type {
        case .keyDown where e.keyCode == keyCode && !e.isARepeat: pressed = true
        case .keyUp where e.keyCode == keyCode: pressed = false
        case .flagsChanged where e.keyCode == keyCode:
            pressed = !isDown  // modifier keys only report "changed"
        case .otherMouseDown, .leftMouseDown, .rightMouseDown:
            if e.buttonNumber == mouseButton { pressed = true }
        case .otherMouseUp, .leftMouseUp, .rightMouseUp:
            if e.buttonNumber == mouseButton { pressed = false }
        default: break
        }
        guard let pressed, pressed != isDown else { return }
        isDown = pressed
        DispatchQueue.main.async { pressed ? self.onPress?() : self.onRelease?() }
    }
}
