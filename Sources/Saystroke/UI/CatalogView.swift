import SwiftUI

/// One entry of profiles/index.json in the repo.
struct CatalogEntry: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var game: String?
    var author: String?
    var description: String?
    var file: String
    var commands: Int?
    var locale: String?
}

struct CatalogIndex: Codable { var profiles: [CatalogEntry] }

@MainActor
final class Catalog: ObservableObject {
    @Published var entries: [CatalogEntry] = []
    @Published var loading = false
    @Published var source = ""
    @Published var error: String?

    func load(from urlString: String) async {
        loading = true; error = nil
        defer { loading = false }
        if let url = URL(string: urlString),
           let (data, resp) = try? await URLSession.shared.data(from: url),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let index = try? JSONDecoder().decode(CatalogIndex.self, from: data) {
            entries = index.profiles
            source = urlString
            return
        }
        // Offline or not published yet: show the profiles bundled with the app.
        if let dir = Store.bundledProfilesDir,
           let data = try? Data(contentsOf: dir.appendingPathComponent("index.json")),
           let index = try? JSONDecoder().decode(CatalogIndex.self, from: data) {
            entries = index.profiles
            source = "bundled"
            error = L("Couldn't reach the online catalog; showing the profiles included with Saystroke.")
        } else {
            error = L("Couldn't load the catalog.")
        }
    }

    func fetch(_ e: CatalogEntry) async throws -> Profile {
        if source == "bundled", let dir = Store.bundledProfilesDir {
            return try Store.decodeProfile(Data(contentsOf: dir.appendingPathComponent(e.file)))
        }
        guard let base = URL(string: source)?.deletingLastPathComponent() else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: base.appendingPathComponent(e.file))
        return try Store.decodeProfile(data)
    }
}

struct CatalogView: View {
    @EnvironmentObject var engine: Engine
    @StateObject private var catalog = Catalog()
    @State private var preview: Profile?
    @State private var fetchError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Community profiles")).font(.largeTitle.weight(.bold))
                Text(L("Ready-made voice commands for games, shared by players. Every profile is checked automatically and reviewed before it's listed, and you see exactly what it presses before installing."))
                    .foregroundStyle(.secondary)
                if let e = catalog.error {
                    Label(e, systemImage: "wifi.slash").font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(24)

            if catalog.loading && catalog.entries.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                        ForEach(catalog.entries) { e in
                            CatalogCard(entry: e, installed: engine.profiles.contains { $0.id == e.id }) {
                                Task {
                                    do { preview = try await catalog.fetch(e) }
                                    catch { fetchError = error.localizedDescription }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    shareFooter.padding(24)
                }
            }
        }
        .task { await catalog.load(from: engine.settings.catalogURL) }
        .sheet(item: $preview) { p in InstallSheet(profile: p) { _ in preview = nil } }
        .alert(L("Couldn't download the profile"), isPresented: .constant(fetchError != nil)) {
            Button("OK") { fetchError = nil }
        } message: { Text(fetchError ?? "") }
    }

    private var shareFooter: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.and.arrow.up.on.square").font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Made a profile for another game?")).font(.headline)
                Text(L("Right-click it in the sidebar → Share with the community. It opens a ready-to-send submission on GitHub."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct CatalogCard: View {
    let entry: CatalogEntry
    let installed: Bool
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "gamecontroller.fill").font(.title2).foregroundStyle(.tint)
                    Spacer()
                    if installed {
                        Label(L("Installed"), systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.green)
                    }
                }
                Text(entry.name).font(.headline)
                if let d = entry.description { Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(3) }
                Spacer(minLength: 0)
                HStack {
                    if let n = entry.commands { Text(String(format: L("%d commands"), n)) }
                    if let l = entry.locale { Text("· " + Locales.name(l)) }
                    Spacer()
                    if let a = entry.author { Text("@" + a) }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// Preview of everything a profile will do, then install. Used by the catalog and "Import from file".
struct InstallSheet: View {
    @EnvironmentObject var engine: Engine
    let profile: Profile
    let done: (Profile?) -> Void

    var body: some View {
        let problems = Validation.problems(in: profile)
        let exists = engine.profiles.contains { $0.id == Profile.slug(profile.id) }
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(profile.name).font(.title.weight(.bold))
                if let d = profile.description { Text(d).foregroundStyle(.secondary) }
                HStack(spacing: 14) {
                    Label(profile.appMatch.joined(separator: ", "), systemImage: "app.badge")
                    Label(Locales.name(profile.localeID), systemImage: "globe")
                    if let a = profile.author { Label("@" + a, systemImage: "person") }
                }
                .font(.caption).foregroundStyle(.secondary)
                Text(L("This profile only acts when that game is in front. It never runs programs: it only presses the keys shown below."))
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)

            List {
                if !problems.isEmpty {
                    Section(L("Problems")) {
                        ForEach(problems, id: \.self) { Label($0, systemImage: "xmark.octagon").foregroundStyle(.red) }
                    }
                }
                Section(String(format: L("%d commands"), profile.activeCommands.count)) {
                    ForEach(profile.activeCommands) { c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.phrases.map { "“\($0)”" }.joined(separator: "  ·  ")).font(.body.weight(.medium))
                            Text(c.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Divider()
            HStack {
                if exists { Label(L("You already have this profile; installing replaces it."), systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button(L("Cancel")) { done(nil) }.keyboardShortcut(.cancelAction)
                Button(exists ? L("Replace") : L("Install")) {
                    var p = profile
                    p.id = Profile.slug(p.id)
                    engine.save(p)
                    done(p)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!problems.isEmpty)
            }
            .padding(14)
        }
        .frame(width: 600, height: 560)
    }
}
