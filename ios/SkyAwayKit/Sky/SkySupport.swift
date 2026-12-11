import SwiftUI

public enum SkyColor {
    /// `#RRGGBB` to an sRGB colour.
    public static func color(_ hex: String, opacity: Double = 1) -> Color {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        return Color(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255,
                     blue: Double(v & 0xFF) / 255, opacity: opacity)
    }
}
