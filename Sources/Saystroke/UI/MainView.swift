import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject var engine: Engine
    @ObservedObject var nav: NavState
    @State private var importing = false
    @State private var importPreview: Profile?

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.selection) {
                Section(L("Profiles")) {
                    ForEach(engine.profiles) { p in
                        ProfileRow(profile: p, active: engine.activeProfile?.id == p.id)
                            .tag(MainSection.profile(p.id))
                            .contextMenu { profileMenu(p) }
                    }
                }
                Section {
                    Label(L("Community"), systemImage: "person.2").tag(MainSection.catalog)
                    Label(L("Settings"), systemImage: "gearshape").tag(MainSection.settings)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Menu {
                        Button(L("New profile")) { newProfile() }
                        Button(L("Import from file…")) { importing = true }
                        Button(L("Browse community profiles")) { nav.selection = .catalog }
                    } label: { Label(L("Add"), systemImage: "plus") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    Spacer()
                    StatusPill()
                }
                .padding(10)
            }
        } detail: {
            Group {
            switch nav.selection {
            case .profile(let id):
                if let p = engine.profiles.first(where: { $0.id == id }) {
                    ProfileEditor(profile: p).id(p.id)
                } else {
                    ContentUnavailableView(L("No profile selected"), systemImage: "gamecontroller")
                }
            case .catalog: CatalogView()
            case .settings: SettingsView()
            default:
                ContentUnavailableView(L("Pick a profile"), systemImage: "gamecontroller",
                                       description: Text(L("Each game gets its own profile with its voice commands.")))
            }
            }
            .navigationTitle(title)
        }
        .environment(\.gameArtEnabled, engine.settings.gameArt)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result,
               let data = try? Data(contentsOf: url), let p = try? Store.decodeProfile(data) {
                importPreview = p
            }
        }
        .sheet(item: $importPreview) { p in
            InstallSheet(profile: p) { installed in
                importPreview = nil
                if let installed { nav.selection = .profile(installed.id) }
            }
        }
    }

    private var title: String {
        switch nav.selection {
        case .profile(let id): return engine.profiles.first { $0.id == id }?.name ?? "Saystroke"
        case .catalog: return L("Community")
        case .settings: return L("Settings")
        default: return "Saystroke"
        }
    }

    @ViewBuilder private func profileMenu(_ p: Profile) -> some View {
        Button(L("Duplicate")) {
            var copy = p
            copy.name = p.name + " " + L("copy")
            copy.id = Store.freeID(for: copy.name, existing: engine.profiles)
            engine.save(copy)
            nav.selection = .profile(copy.id)
        }
        Button(L("Export…")) { Sharing.export(p) }
        Button(L("Share with the community…")) { Sharing.submit(p) }
        Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([Store.profileURL(p.id)]) }
        Divider()
        Button(L("Delete"), role: .destructive) {
            engine.delete(p)
            nav.selection = engine.profiles.first.map { .profile($0.id) }
        }
    }

    private func newProfile() {
        var p = Profile.blank(named: L("New game"))
        p.id = Store.freeID(for: p.name, existing: engine.profiles)
        engine.save(p)
        nav.selection = .profile(p.id)
    }
}

struct ProfileRow: View {
    let profile: Profile
    let active: Bool
    var body: some View {
        HStack(spacing: 9) {
            GameTile(name: profile.name, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                Text(String(format: L("%d commands"), profile.activeCommands.count))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if active {
                Circle().fill(.green).frame(width: 7, height: 7).help(L("Active now"))
            }
        }
    }
}

/// Small live status at the bottom of the sidebar.
struct StatusPill: View {
    @EnvironmentObject var engine: Engine
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .help(engine.status)
    }
    private var color: Color {
        if !engine.settings.enabled { return .gray }
        if engine.listening { return engine.gateOpen ? .green : .orange }
        return .gray
    }
    private var text: String {
        if !engine.settings.enabled { return L("Off") }
        if engine.listening { return engine.gateOpen ? L("Listening") : L("Ready") }
        return L("Waiting for a game")
    }
}

enum Sharing {
    static let repo = "https://github.com/vvelc/saystroke"

    static func export(_ p: Profile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(p.id).json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            try? Store.encodeProfile(p).write(to: url)
        }
    }

    /// Exports the file and opens a prefilled GitHub issue to submit it.
    static func submit(_ p: Profile) {
        export(p)
        var c = URLComponents(string: "\(repo)/issues/new")!
        c.queryItems = [
            .init(name: "template", value: "profile.yml"),
            .init(name: "title", value: "Profile: \(p.name)"),
        ]
        if let url = c.url { NSWorkspace.shared.open(url) }
    }
}
