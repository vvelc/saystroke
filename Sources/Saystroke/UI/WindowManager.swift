import AppKit
import SwiftUI

enum MainSection: Hashable {
    case profile(String)
    case profiles, catalog, settings
}

/// Owns the app's two windows: the main one (profiles, community, settings) and onboarding.
final class WindowManager: NSObject, NSWindowDelegate {
    let engine: Engine
    let nav = NavState()
    private var main: NSWindow?
    private var onboarding: NSWindow?

    init(engine: Engine) { self.engine = engine }

    func showMain(_ section: MainSection) {
        switch section {
        case .profiles:
            if case .profile = nav.selection {} else {
                nav.selection = engine.activeProfile.map { .profile($0.id) }
                    ?? engine.profiles.first.map { .profile($0.id) } ?? .catalog
            }
        default: nav.selection = section
        }
        if main == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Saystroke"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.setFrameAutosaveName("SaystrokeMain")
            w.contentView = NSHostingView(rootView: MainView(nav: nav).environmentObject(engine))
            w.minSize = NSSize(width: 820, height: 520)
            w.delegate = self
            // A menu bar app's windows otherwise float over whatever full-screen app is in front.
            w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenPrimary]
            w.center()
            main = w
        }
        present(main!)
    }

    func showOnboarding(startAt page: Int? = nil) {
        if let page { onboarding?.close(); onboarding = nil; OnboardingView.debugStartPage = page }
        if onboarding == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 500),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenNone]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: OnboardingView(onFinish: { [weak self] in
                self?.onboarding?.close()
                self?.showMain(.profiles)
            }).environmentObject(engine))
            w.center()
            onboarding = w
        }
        present(onboarding!)
    }

    /// Debug: saves a PNG of every visible window of the app into `dir`.
    func snapshot(to dir: URL) {
        for (i, w) in NSApp.windows.enumerated() where w.isVisible && w.frame.height > 100 {
            guard let view = w.contentView?.superview ?? w.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = (w.title.isEmpty ? "window" : w.title) + "-\(i).png"
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name))
        }
    }

    /// Like Raycast: a Dock icon (and Cmd-Tab) while a window is open, menu bar only otherwise.
    private func present(_ w: NSWindow) {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        if closing === onboarding {
            engine.refresh()  // permissions may have changed
        }
        let others = [main, onboarding].compactMap { $0 }.filter { $0 !== closing && $0.isVisible }
        if others.isEmpty {
            DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

final class NavState: ObservableObject {
    @Published var selection: MainSection? = nil
}
