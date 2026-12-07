import SwiftUI

extension Color {
    /// Saystroke's coral, the middle of the app icon's orange-to-pink gradient.
    static let brand = Color(red: 0.93, green: 0.31, blue: 0.29)
}

/// A game's monogram tile ("RN" for Ready or Not), colored from its name so each game keeps its color.
/// When Steam has the game (found by name), its cover art replaces the monogram.
struct GameTile: View {
    let name: String
    var size: CGFloat = 28
    @Environment(\.gameArtEnabled) private var artEnabled
    @State private var art: NSImage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        shape
            .fill(LinearGradient(colors: [hue(0.0), hue(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Text(monogram).font(.system(size: size * 0.4, weight: .bold, design: .rounded)).foregroundStyle(.white))
            .overlay {
                if let art, artEnabled {
                    // Portrait cover, top-aligned: the square shows the key art, not the logo at the bottom.
                    Color.clear.overlay(alignment: .top) {
                        Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    }
                    .clipShape(shape)
                    .transition(.opacity)
                }
            }
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
            .frame(width: size, height: size)
            .animation(.easeOut(duration: 0.25), value: art != nil)
            .task(id: artEnabled ? name : "") {
                art = artEnabled ? await GameArt.shared.image(for: name) : nil
            }
            .shadow(color: .black.opacity(0.18), radius: size * 0.08, y: size * 0.04)
            .accessibilityHidden(true)
    }

    private var monogram: String {
        let skip: Set<String> = ["or", "of", "the", "and", "a", "de", "la", "el", "y"]
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let main = words.filter { !skip.contains($0.lowercased()) }
        let picked = (main.isEmpty ? words : main).prefix(2).compactMap(\.first)
        return picked.isEmpty ? "?" : String(picked).uppercased()
    }

    private func hue(_ shift: Double) -> Color {
        var h: UInt64 = 1469598103934665603
        for b in name.lowercased().utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        let base = Double(h % 360) / 360
        return Color(hue: (base + shift).truncatingRemainder(dividingBy: 1), saturation: 0.62, brightness: 0.78 - shift)
    }
}
