import SwiftUI
import QuackCore

extension Color {
    /// "#RRGGBB".
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Theme {
    static let cream = Color(hex: "#FFF8E7")
    static let ink = Color(hex: "#3D2C1E")
    static let orange = Color(hex: "#FF8C1A")
    static let heart = Color(hex: "#FF4D6D")
    static let sky = Color(hex: "#CDEFFF")
    static let skyDeep = Color(hex: "#8FD3FF")
    static let grass = Color(hex: "#9ED67A")
    static let grassDark = Color(hex: "#7CC05A")
    static let night = Color(hex: "#2B3A67")

    static func accent(_ species: Species) -> Color { Color(hex: species.accentHex) }

    /// Sky by hour and weather.
    static func sky(hour: Int, raining: Bool) -> [Color] {
        if raining { return [Color(hex: "#AFC3D6"), Color(hex: "#DCE6EF")] }
        switch hour {
        case 6..<9: return [Color(hex: "#FFD6A5"), Color(hex: "#FFF1D6")]
        case 9..<18: return [skyDeep, sky]
        case 18..<21: return [Color(hex: "#FFB4A2"), Color(hex: "#FFE5D9")]
        default: return [night, Color(hex: "#5C6FA8")]
        }
    }
}

/// Row of hearts (filled / empty).
struct HeartsView: View {
    let hearts: Int
    let maxHearts: Int
    var size: CGFloat = 16
    var tint: Color = Theme.heart

    var body: some View {
        HStack(spacing: size * 0.18) {
            ForEach(0..<maxHearts, id: \.self) { i in
                Image(systemName: i < hearts ? "heart.fill" : "heart")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < hearts ? tint : tint.opacity(0.35))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hearts) cuori su \(maxHearts)")
    }
}
