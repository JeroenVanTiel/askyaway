import SwiftUI

/// Neutral UI chrome from the UI examples (background, ink, outlines, the one accent blue). Sky
/// colours never live here: they come from the sky model. Dark variants keep the same roles.
enum Theme {
    static let background = dynamic(light: 0xECEDF2, dark: 0x0F1118)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1A1D26)
    static let surfaceMuted = dynamic(light: 0xF3F4F8, dark: 0x22252F)
    static let ink = dynamic(light: 0x16181D, dark: 0xF2F3F7)
    static let inkSecondary = dynamic(light: 0x474C59, dark: 0xB4B8C4)
    static let outline = dynamic(light: 0x7C8190, dark: 0x6B7080)
    static let hairline = dynamic(light: 0xDCDFE6, dark: 0x2E3240)
    static let track = dynamic(light: 0xE2E5EA, dark: 0x2A2E39)
    static let accent = dynamic(light: 0x1B3FA8, dark: 0x5B7FE8)
    static let onAccent = Color.white
    /// Text drawn over the sky (always on the scrim, NFR-005).
    static let onSky = Color.white
    /// Soft shadow under text on the sky, for clouds that pass behind it (NFR-005).
    static let skyTextShadow = Color.black.opacity(0.35)
    /// Daylight band: night, day and the twilight edge (neutral chrome for the band, not the sky).
    static let bandNight = dynamic(light: 0x1C2242, dark: 0x1C2242)
    static let bandDay = dynamic(light: 0x8CC3F0, dark: 0x6FA8DA)
    static let bandTwilight = dynamic(light: 0xF2A65A, dark: 0xE09048)

    static let panelCorner: CGFloat = 28
    static let cardCorner: CGFloat = 24
    static let gutter: CGFloat = 20

    /// The smallest a single-line text may shrink to before it is cut off (docs/qa/single-line.v1.json).
    static let singleLineScale: CGFloat = 0.8

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { trait in
            let v = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

extension View {
    /// Keeps a text on one line: it shrinks a little (to `Theme.singleLineScale`) rather than wrap.
    /// At accessibility text sizes it wraps again, so large text is never shrunk away.
    func singleLine() -> some View { modifier(SingleLine()) }
}

private struct SingleLine: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : Theme.singleLineScale)
            .allowsTightening(true)
            .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
    }
}
