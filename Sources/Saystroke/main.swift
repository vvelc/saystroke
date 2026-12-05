import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    let engine = Engine()
    private var windows: WindowManager!
    private var bag: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ note: Notification) {
        Log.write("=== Saystroke \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?") starts (data: \(Store.root.path))")
        windows = WindowManager(engine: engine)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu(); menu.delegate = self
        statusItem.menu = menu
        engine.$listening.combineLatest(engine.$gateOpen, engine.$settings)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateIcon() }
            .store(in: &bag)
        installTestHooks()
        NSApp.mainMenu = buildMainMenu()

        if !engine.settings.onboardingDone || !Engine.allPermissions {
            windows.showOnboarding()
        }
    }

    /// Clicking the Dock icon with no window open shows the profiles.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { windows.showMain(.profiles) }
        return true
    }

    /// Shown only while a window is open (the app is in the Dock then).
    private func buildMainMenu() -> NSMenu {
        let bar = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let m = NSMenu(title: title); items.forEach(m.addItem); top.submenu = m; bar.addItem(top)
        }
        func it(_ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.keyEquivalentModifierMask = mods; i.target = target; return i
        }
        sub("Saystroke", [
            it(L("About Saystroke"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            it(L("Settings…"), #selector(openSettings), ",", target: self),
            it(L("Community profiles…"), #selector(openCatalog), target: self),
            .separator(),
            it(L("Hide Saystroke"), #selector(NSApplication.hide(_:)), "h"),
            it(L("Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            .separator(),
            it(L("Quit Saystroke"), #selector(NSApplication.terminate(_:)), "q"),
        ])
        sub(L("Edit"), [
            it(L("Undo"), Selector(("undo:")), "z"),
            it(L("Redo"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            it(L("Cut"), #selector(NSText.cut(_:)), "x"),
            it(L("Copy"), #selector(NSText.copy(_:)), "c"),
            it(L("Paste"), #selector(NSText.paste(_:)), "v"),
            it(L("Select All"), #selector(NSText.selectAll(_:)), "a"),
        ])
        let window = [
            it(L("Close"), #selector(NSWindow.performClose(_:)), "w"),
            it(L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
        ]
        sub(L("Window"), window)
        NSApp.windowsMenu = bar.items.last?.submenu
        return bar
    }

    // MARK: menu bar

    /// The app's waveform, monochrome as macOS expects in the menu bar: slashed = turned off, plain = on.
    /// (Whether it is hearing right now is in the menu's first line.)
    private func updateIcon() {
        let active = engine.settings.enabled
        let img = NSImage(systemSymbolName: active ? "waveform" : "waveform.slash", accessibilityDescription: "Saystroke")
            ?? NSImage(systemSymbolName: "waveform", accessibilityDescription: "Saystroke")
        img?.isTemplate = true
        statusItem.button?.image = img
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func info(_ s: String) {
            let i = NSMenuItem(title: s, action: nil, keyEquivalent: ""); i.isEnabled = false; menu.addItem(i)
        }
        // macOS 26+ draws menu icons; every actionable item gets one so the column lines up.
        func icon(_ i: NSMenuItem, _ symbol: String) {
            i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        func item(_ title: String, _ sel: Selector, _ symbol: String, key: String = "", on: Bool? = nil) {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            i.target = self
            icon(i, symbol)
            if let on { i.state = on ? .on : .off }
            menu.addItem(i)
        }
        info(engine.status)
        if !engine.lastHeard.isEmpty { info(String(format: L("Heard: %@"), String(engine.lastHeard.suffix(50)))) }
        if !engine.lastFired.isEmpty { info(String(format: L("Last command: %@"), engine.lastFired)) }

        if !engine.misses.isEmpty {
            let sub = NSMenu()
            let head = NSMenuItem(title: L("Click to add it as another way to say the command"), action: nil, keyEquivalent: "")
            head.isEnabled = false
            sub.addItem(head)
            for (i, m) in engine.misses.enumerated() {
                let title = m.suggestion.map { "“\(m.text)” → \($0.phrase)?" } ?? "“\(m.text)”"
                let it = NSMenuItem(title: title, action: m.suggestion == nil ? nil : #selector(addAlias(_:)), keyEquivalent: "")
                it.target = self; it.tag = i; it.isEnabled = m.suggestion != nil
                sub.addItem(it)
            }
            let parent = NSMenuItem(title: String(format: L("Not understood (%d)"), engine.misses.count), action: nil, keyEquivalent: "")
            icon(parent, "questionmark.bubble")
            parent.submenu = sub
            menu.addItem(parent)
        }
        menu.addItem(.separator())
        item(L("Enabled"), #selector(toggleEnabled), "waveform", on: engine.settings.enabled)
        let modes = NSMenu()
        for (i, m) in ListenMode.allCases.enumerated() {
            let it = NSMenuItem(title: m.label, action: #selector(setMode(_:)), keyEquivalent: "")
            it.target = self; it.tag = i; it.state = engine.settings.listenMode == m ? .on : .off
            modes.addItem(it)
        }
        let modeItem = NSMenuItem(title: L("Listening mode"), action: nil, keyEquivalent: "")
        icon(modeItem, "ear")
        modeItem.submenu = modes
        menu.addItem(modeItem)
        item(L("Test mode (act in any app)"), #selector(toggleTest), "testtube.2", on: engine.settings.testMode)
        menu.addItem(.separator())
        item(L("Profiles…"), #selector(openProfiles), "gamecontroller")
        item(L("Community profiles…"), #selector(openCatalog), "person.2")
        item(L("Settings…"), #selector(openSettings), "gearshape", key: ",")
        if !Engine.allPermissions { item(L("Finish setup (permissions)…"), #selector(openOnboarding), "exclamationmark.triangle") }
        menu.addItem(.separator())
        item(L("Open log"), #selector(openLog), "doc.text")
        let quit = NSMenuItem(title: L("Quit Saystroke"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        icon(quit, "power")
        menu.addItem(quit)
    }

    @objc private func addAlias(_ sender: NSMenuItem) {
        guard sender.tag < engine.misses.count else { return }
        engine.addAlias(engine.misses[sender.tag])
    }
    @objc private func toggleEnabled() { engine.settings.enabled.toggle() }
    @objc private func toggleTest() { engine.settings.testMode.toggle() }
    @objc private func setMode(_ sender: NSMenuItem) { engine.settings.listenMode = ListenMode.allCases[sender.tag] }
    @objc private func openProfiles() { windows.showMain(.profiles) }
    @objc private func openCatalog() { windows.showMain(.catalog) }
    @objc private func openSettings() { windows.showMain(.settings) }
    @objc private func openOnboarding() { windows.showOnboarding() }
    @objc private func openLog() { NSWorkspace.shared.open(Log.url) }

    // MARK: test hooks (distributed notifications, used for automated checks)

    private func installTestHooks() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("Saystroke.simulate"), object: nil, queue: .main) { [weak self] n in
            guard let text = n.object as? String else { return }
            Log.write("Simulated: \"\(text)\"")
            self?.engine.simulate(text)
        }
        dnc.addObserver(forName: .init("Saystroke.addAlias"), object: nil, queue: .main) { [weak self] n in
            guard let self, let s = n.object as? String, let i = Int(s), i < self.engine.misses.count else { return }
            self.engine.addAlias(self.engine.misses[i])
        }
        dnc.addObserver(forName: .init("Saystroke.show"), object: nil, queue: .main) { [weak self] n in
            let what = n.object as? String ?? ""
            if what.hasPrefix("onboarding-"), let page = Int(what.dropFirst(11)) {
                self?.windows.showOnboarding(startAt: page); return
            }
            switch what {
            case "onboarding": self?.windows.showOnboarding()
            case "catalog": self?.windows.showMain(.catalog)
            case "settings": self?.windows.showMain(.settings)
            default: self?.windows.showMain(.profiles)
            }
        }
        dnc.addObserver(forName: .init("Saystroke.snapshot"), object: nil, queue: .main) { [weak self] n in
            guard let path = n.object as? String else { return }
            self?.windows.snapshot(to: URL(fileURLWithPath: path))
        }
        dnc.addObserver(forName: .init("Saystroke.dump"), object: nil, queue: .main) { [weak self] _ in
            guard let e = self?.engine else { return }
            Log.write("STATE profile=\(e.activeProfile?.id ?? "-") listening=\(e.listening) gate=\(e.gateOpen) mode=\(e.settings.listenMode.rawValue) status=\(e.status) profiles=\(e.profiles.map(\.id))")
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
