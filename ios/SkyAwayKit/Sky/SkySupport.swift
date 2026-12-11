import SwiftUI

/// Mulberry32, the same deterministic generator as the web renderer, so stars, rain and snow land in
/// the same places on every platform.
public struct SkyRandom {
    private var state: UInt32

    public init(seed: UInt32) { state = seed }

    public mutating func next() -> Double {
        state = state &+ 0x6d2b79f5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4294967296
    }
}

public enum SkyColor {
    /// `#RRGGBB` to an sRGB colour.
    public static func color(_ hex: String, opacity: Double = 1) -> Color {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        return Color(.sRGB, red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255,
                     blue: Double(v & 0xFF) / 255, opacity: opacity)
    }

    /// Mixes a `#RRGGBB` colour towards white by t in sRGB (clouds.v1.json `tones`).
    public static func towardsWhite(_ hex: String, _ t: Double) -> String {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        let channels = [v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF].map { c -> Int in
            let mixed = Double(c) + Double(255 - c) * t
            return Int((mixed + 0.5).rounded(.down)) // JS Math.round
        }
        return "#" + channels.map { String(format: "%02X", $0) }.joined()
    }

    /// Mixes two `#RRGGBB` colours in sRGB: t = 0 gives a, 1 gives b (web `mixHex`).
    public static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        let x = Int(a.dropFirst(), radix: 16) ?? 0, y = Int(b.dropFirst(), radix: 16) ?? 0
        let channels = [16, 8, 0].map { shift -> Int in
            let c = Double(x >> shift & 0xFF), d = Double(y >> shift & 0xFF)
            return Int((c + (d - c) * t + 0.5).rounded(.down)) // JS Math.round
        }
        return "#" + channels.map { String(format: "%02X", $0) }.joined()
    }
}

/// Moving air, decided by the model's `wind` / `storm` overlays (web `Air`).
public enum SkyAir: Sendable, Equatable {
    case calm, wind, storm

    public static func of(_ overlays: [Overlay]) -> SkyAir {
        overlays.contains(.storm) ? .storm : overlays.contains(.wind) ? .wind : .calm
    }

    // Sky v3 rules (docs/design/sky-v3), same numbers as web/src/lib/sky-svg.ts `AIR`.
    static let stretch = 1.7
    static let thin = 0.7
    static let stormGrey = "#2A2F3A"
    static let stormDark = 0.55

    /// Rain slant as dx per dy.
    var rainSlant: Double {
        switch self {
        case .calm: return 3.0 / 16
        case .wind: return 0.55
        case .storm: return 1.1
        }
    }
    /// Cloud drift as a share of the sky width, and the loop length factor.
    var drift: (share: Double, pace: Double) {
        switch self {
        case .calm: return (0.03, 1)
        case .wind: return (0.08, 0.4)
        case .storm: return (0.12, 0.25)
        }
    }
    var rainCount: Int { self == .storm ? 40 : 26 }
    /// Gust streaks: count, colour, opacity, seconds to cross the sky.
    var gusts: (count: Int, colour: String, opacity: Double, seconds: Double)? {
        switch self {
        case .calm: return nil
        case .wind: return (3, "#FFFFFF", 0.35, 7)
        case .storm: return (5, "#C9D1DC", 0.3, 3.5)
        }
    }
}

/// "tall" is the 2:3 panel; "wide" the 5:3 card with text over the sky (UI examples).
public enum SkyShape: Sendable {
    case tall, wide
}

/// Virtual canvas geometry, identical to the web renderer's TALL and WIDE boxes. The canvas is drawn
/// in these units and scaled to fill the view, anchored bottom-centre (SVG "xMidYMax slice").
public struct SkyGeometry: Sendable, Equatable {
    public var w: Double
    public var h: Double
    public var hillH: Double
    public var hillTop: Double
    /// The sky area ends where the hill's sides meet the panel (horizon.v1.json `sky_area`).
    public var horizonY: Double
    /// Top line for bodies at 90 degrees.
    public var zenithY: Double

    public init(w: Double, h: Double, zenithY: Double, hillHeight: Double = SkyAssets.shared.hill.height) {
        self.w = w
        self.h = h
        hillH = hillHeight * h
        hillTop = h - hillH
        horizonY = hillTop + 0.6 * hillH
        self.zenithY = zenithY
    }

    public static let tall = SkyGeometry(w: 400, h: 600, zenithY: 110)
    public static let wide = SkyGeometry(w: 600, h: 360, zenithY: 60)

    public static func of(_ shape: SkyShape) -> SkyGeometry { shape == .tall ? tall : wide }

    /// Hill surface height at panel x fraction, as a fraction of the hill box (cubic solved for x).
    public static func hillSurface(_ xFrac: Double) -> Double {
        let hill = SkyAssets.shared.hill
        let v = hill.d.split(whereSeparator: { $0 == " " || $0.isLetter }).compactMap { Double($0) }
        guard v.count >= 8 else { return 0.6 }
        func bez(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            let u = 1 - t
            return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
        }
        let target = xFrac * hill.boxW
        var lo = 0.0, hi = 1.0
        for _ in 0..<50 {
            let mid = (lo + hi) / 2
            if bez(mid, v[0], v[2], v[4], v[6]) < target { lo = mid } else { hi = mid }
        }
        return bez((lo + hi) / 2, v[1], v[3], v[5], v[7]) / hill.boxH
    }

    /// Sun/moon centre y (horizon.v1.json `body_placement`).
    public func bodyCentreY(altitude: Double, x xFrac: Double) -> Double {
        let ground = hillTop + Self.hillSurface(xFrac) * hillH
        return ground - (max(altitude, 0) / 90) * (ground - zenithY)
    }

    /// Body centre x for a model x fraction (sun_x, moon_x), as in the web renderer.
    public func bodyX(_ fraction: Double) -> Double { 40 + fraction * (w - 80) }
}

/// Text scrim for wide cards: [y fraction, black alpha] (web TEXT_SCRIM), keeps white text at AA.
public let skyTextScrim: [(Double, Double)] = [(0, 0.22), (0.3, 0.22), (0.62, 0.2), (0.8, 0.55), (1, 0.6)]
