import Foundation

// Sky art v3 scene, a line-by-line port of renderSkySvg in web/src/lib/sky-svg.ts. It builds the same
// SVG element tree with the same random draws, so a sky looks the same on the web and on iOS; a golden
// test (fixtures/sky-scenes) compares the two. The SwiftUI painter in SkyAwayKit draws this tree.

/// One SVG element: name, attributes in order, children.
public struct SkyElement: Sendable {
    public var name: String
    public var attrs: [(String, String)]
    public var children: [SkyElement]

    public init(_ name: String, _ attrs: [(String, String)] = [], _ children: [SkyElement] = []) {
        self.name = name
        self.attrs = attrs
        self.children = children
    }

    public subscript(_ key: String) -> String? { attrs.first { $0.0 == key }?.1 }

    /// The element as SVG markup, as the web renderer writes it.
    public var svg: String {
        let a = attrs.map { " \($0.0)=\"\(Self.escape($0.1))\"" }.joined()
        if children.isEmpty { return "<\(name)\(a)/>" }
        return "<\(name)\(a)>" + children.map(\.svg).joined() + "</\(name)>"
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    func removing(_ key: String) -> SkyElement {
        SkyElement(name, attrs.filter { $0.0 != key }, children.map { $0.removing(key) })
    }
}

/// The part of the sky model output the renderer reads (web `SkyView`).
public struct SkyView: Equatable {
    public var gradient: [String]
    public var horizon: String
    public var overlays: [Overlay]
    public var weather: SkyWeather
    public var light: SkyLight
    public var cloud: String
    public var cloudGrey: String
    public var fog: String
    public var sunX: Double?
    public var sunAltitudeDeg: Double
    public var moonX: Double?
    public var moonAltitudeDeg: Double
    public var moonPhase: Double

    public init(gradient: [String], horizon: String, overlays: [Overlay], weather: SkyWeather, light: SkyLight,
                cloud: String, cloudGrey: String, fog: String, sunX: Double?, sunAltitudeDeg: Double,
                moonX: Double?, moonAltitudeDeg: Double, moonPhase: Double) {
        self.gradient = gradient
        self.horizon = horizon
        self.overlays = overlays
        self.weather = weather
        self.light = light
        self.cloud = cloud
        self.cloudGrey = cloudGrey
        self.fog = fog
        self.sunX = sunX
        self.sunAltitudeDeg = sunAltitudeDeg
        self.moonX = moonX
        self.moonAltitudeDeg = moonAltitudeDeg
        self.moonPhase = moonPhase
    }

    public init(_ e: SkyExpected) {
        self.init(gradient: e.gradient, horizon: e.horizon, overlays: e.overlays, weather: e.weather, light: e.light,
                  cloud: e.cloud, cloudGrey: e.cloudGrey, fog: e.fog, sunX: e.sunX, sunAltitudeDeg: e.sunAltitudeDeg,
                  moonX: e.moonX, moonAltitudeDeg: e.moonAltitudeDeg, moonPhase: e.moonPhase)
    }
}

/// "tall" is the 2:3 panel; "wide" the 5:3 card with text over the sky.
public enum SkyShape: Sendable {
    case tall, wide

    /// Card height in design units (the width is always 280).
    public var height: Double { self == .tall ? 420 : 168 }
}

/// Text scrim for wide cards: [y fraction, black alpha] (web TEXT_SCRIM), keeps white text at AA.
public let skyTextScrim: [(Double, Double)] = [(0, 0.24), (0.3, 0.24), (0.62, 0.2), (0.8, 0.55), (1, 0.6)]
/// Text scrim for cards with text only along the top (web TEXT_SCRIM_TOP).
public let skyTextScrimTop: [(Double, Double)] = [(0, 0.24), (0.3, 0.24), (0.45, 0.22), (0.65, 0)]

/// Where the sky is darkened for white text (web `scrim` option).
public enum SkyScrim: Sendable, Equatable {
    /// No shade.
    case none
    /// Text only in the top 45% (main panel, onboarding preview): the horizon keeps its colour.
    case top
    /// Text from top to bottom (share card, Their day header, widgets).
    case card
}

/// Mulberry32, the same deterministic generator as the web renderer (`rng`).
public struct SkyRandom: Sendable {
    private var state: UInt32

    public init(seed: UInt32) { state = seed }
    /// JS `seed | 0`: any integer, wrapped to 32 bits.
    public init(seed: Int) { state = UInt32(truncatingIfNeeded: seed) }

    public mutating func next() -> Double {
        state = state &+ 0x6d2b79f5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4294967296
    }
}

/// sRGB colour helpers with JS rounding (web `mix`, `desat`).
public enum SkyHex {
    static func rgb(_ h: String) -> [Double] {
        let v = Int(h.dropFirst(), radix: 16) ?? 0
        return [Double(v >> 16 & 0xFF), Double(v >> 8 & 0xFF), Double(v & 0xFF)]
    }

    static func hex(_ c: [Double]) -> String {
        "#" + c.map { String(format: "%02X", Int(max(0, min(255, ($0 + 0.5).rounded(.down))))) }.joined()
    }

    /// t = 0 gives a, 1 gives b.
    public static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        let x = rgb(a), y = rgb(b)
        return hex(zip(x, y).map { $0 + ($1 - $0) * t })
    }

    public static func desat(_ c: String, _ t: Double) -> String {
        let v = rgb(c), l = 0.3 * v[0] + 0.59 * v[1] + 0.11 * v[2]
        return hex(v.map { $0 + (l - $0) * t })
    }
}

/// JS `toFixed`.
func fixed(_ v: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", v) }
/// The web renderer's `f`: one decimal.
func f(_ v: Double) -> String { fixed(v, 1) }
/// JS number to string: integers without a decimal point, others shortest round trip.
func js(_ v: Double) -> String {
    if v == v.rounded(), abs(v) < 1e15 { return String(Int(v)) }
    return "\(v)"
}

public enum SkyScene {
    /// Card width in design units.
    public static let width: Double = 280

    /// The scene for one sky; the root is the `svg` element.
    public static func build(_ sky: SkyView, art: SkyArt, shape: SkyShape = .tall, land: SkyLand = .hills,
                             seed: Int = 1, scrim: SkyScrim = .none, id: String = "sky", label: String? = nil) -> SkyElement {
        var b = Builder(sky: sky, art: art, H: shape.height, land: land, seed: seed)
        return b.render(scrim: scrim, id: id, label: label)
    }

    /// Ground (hills arc) y at design x, in design units from the top of the card.
    public static func groundY(art: SkyArt, shape: SkyShape, x: Double) -> Double {
        Geo(H: shape.height, S: art.design.size, art: art).arcY(x)
    }

    /// Sun or moon centre y: on the ground at 0 degrees, rising towards a fifth of the design height by 60.
    public static func bodyCentre(art: SkyArt, shape: SkyShape, x: Double, altitudeDeg: Double) -> Double {
        let g = Geo(H: shape.height, S: art.design.size, art: art)
        return g.bodyCentre(x, altitudeDeg)
    }

    /// How far the highest visible sun or moon has climbed into the top text band: 0 while its centre is
    /// below half the card height, 1 once it is in the top quarter. The Their day header darkens its top
    /// by this much so its text stays readable over a high sun (owner decision 2026-12-13).
    public static func highBodyShade(_ sky: SkyView, art: SkyArt, shape: SkyShape) -> Double {
        let w = art.weather[sky.weather.rawValue] ?? SkyArt.Weather()
        guard w.hideBodies != true else { return 0 }
        let g = Geo(H: shape.height, S: art.design.size, art: art)
        func centre(_ x: Double, _ altitude: Double) -> Double { g.bodyCentre(g.W * (0.1 + 0.8 * x), altitude) }
        var ys: [Double] = []
        if sky.overlays.contains(.sun), let x = sky.sunX { ys.append(centre(x, sky.sunAltitudeDeg)) }
        if sky.overlays.contains(.moon), let x = sky.moonX { ys.append(centre(x, sky.moonAltitudeDeg)) }
        guard let y = ys.min() else { return 0 }
        let from = 0.5 * g.H, to = 0.26 * g.H
        return min(max((from - y) / (from - to), 0), 1)
    }
}

struct Geo {
    let H: Double, D: Double, W: Double, arc: [Double]

    init(H: Double, S: Double, art: SkyArt) {
        self.H = H
        D = min(H, 1.5 * S)
        W = art.design.w
        arc = art.ground.arc
    }

    func Y(_ share: Double) -> Double { H - (1 - share) * D }

    func arcY(_ x: Double) -> Double {
        let e = arc[0], m = arc[1], t = x / W
        return Y((1 - t) * (1 - t) * e + 2 * t * (1 - t) * m + t * t * e)
    }

    func bodyCentre(_ x: Double, _ altitudeDeg: Double) -> Double {
        let ground = arcY(x)
        let t = (min(max(altitudeDeg, 0), 60) / 60).squareRoot()
        return ground - t * (ground - Y(0.2))
    }
}

private typealias E = SkyElement

private struct CloudShape {
    var w: Double
    var h: Double
    var draw: (Double, Double) -> [SkyElement]
}

private struct Builder {
    let sky: SkyView
    let art: SkyArt
    let g: Geo
    let land: SkyLand
    var rng: SkyRandom
    let W: Double
    let S: Double
    let still: Double
    let w: SkyArt.Weather

    init(sky: SkyView, art: SkyArt, H: Double, land: SkyLand, seed: Int) {
        self.sky = sky
        self.art = art
        g = Geo(H: H, S: art.design.size, art: art)
        self.land = land
        rng = SkyRandom(seed: seed)
        W = art.design.w
        S = art.design.size
        still = art.design.stillS
        w = art.weather[sky.weather.rawValue] ?? SkyArt.Weather()
    }

    mutating func r() -> Double { rng.next() }

    func pill(_ x: Double, _ y: Double, _ bw: Double, _ h: Double, _ fill: String, _ op: Double = 1) -> SkyElement {
        var a = [("x", f(x)), ("y", f(y)), ("width", f(bw)), ("height", f(h)), ("rx", f(h / 2)), ("fill", fill)]
        if op < 1 { a.append(("fill-opacity", js(op))) }
        return E("rect", a)
    }

    func translate(_ values: String, dur: String, begin: String? = nil, glide: Bool = false) -> SkyElement {
        var a: [(String, String)] = glide ? [("data-glide", "1")] : []
        a += [("attributeName", "transform"), ("type", "translate"), ("values", values), ("dur", dur)]
        if let begin { a.append(("begin", begin)) }
        a.append(("repeatCount", "indefinite"))
        return E("animateTransform", a)
    }

    func cloudShape(_ kind: String, _ k: Double, _ c: String) -> CloudShape {
        let C = art.clouds
        func N(_ key: String) -> Double { C[key] ?? 0 }
        let wind = w.wind == true
        switch kind {
        case "band":
            let h = S * N("band_h") * k, bw = W * N("band_width") * min(k, 1.25)
            return CloudShape(w: bw, h: h) { x, y in [pill(x, y, bw, h, c, N("band_opacity"))] }
        case "single":
            var h = S * N("single_h") * k, bw = h / N("single_ratio")
            if wind { bw *= N("wind_stretch"); h *= N("wind_thin") }
            let hh = h, ww = bw
            return CloudShape(w: ww, h: hh) { x, y in [pill(x, y, ww, hh, c, N("single_opacity"))] }
        case "stacked":
            var h = S * N("base_h") * k, bw = h / N("base_ratio")
            let tw = bw * N("top_width")
            if wind { bw *= N("wind_stretch"); h *= N("wind_thin") }
            let th = h * N("top_height"), rise = th * N("top_rise"), hh = h, ww = bw
            return CloudShape(w: ww, h: hh + rise) { x, y in
                [pill(x + ww * N("top_inset"), y, tw, th, c, N("pill_opacity")), pill(x, y + rise, ww, hh, c, N("pill_opacity"))]
            }
        default:
            let hb = S * N("stair_h") * k, wb = hb / N("stair_ratio"), hf = hb * N("front_scale"), wf = wb * N("front_scale")
            let fx = wb * N("front_x"), fy = hb * N("front_y"), back = SkyHex.mix(c, sky.cloudGrey, N("back_shade"))
            return CloudShape(w: max(wb, fx + wf), h: fy + hf) { x, y in
                [pill(x, y, wb, hb, back), pill(x + fx, y + fy, wf, hf, c)]
            }
        }
    }

    mutating func precipitation(windy: Bool) -> [SkyElement] {
        let R = art.rain, Sn = art.snow, Hl = art.hail, H = g.H
        var out: [SkyElement] = []
        func more(_ count: Double) -> Int { Int((count * H / S + 0.5).rounded(.down)) }
        if let rain = w.rain {
            let count = rain[0], len = rain[1], secs = rain[2]
            let slant = w.storm == true ? R["storm_slant"]! : (w.wind == true || windy) ? R["wind_slant"]! : R["slant"]!
            let reach = W + 60 + (w.storm == true ? slant * H : 0)
            for _ in 0..<more(count) {
                let x = r() * reach - 10, y = r() * H
                let begin = "-" + fixed(r() * secs, 2) + "s"
                out.append(E("line", [("x1", f(x)), ("y1", f(y - H)), ("x2", f(x - slant * len)), ("y2", f(y - H + len)),
                                      ("stroke", "#FFFFFF"), ("stroke-width", js(R["width"]!)), ("stroke-linecap", "round"),
                                      ("opacity", js(R["opacity"]!))],
                              [translate("0 0;\(f(-slant * H)) \(f(H))", dur: "\(js(secs))s", begin: begin)]))
            }
        }
        if let snow = w.snow {
            let count = snow[0], secs = snow[1], blow = w.snowWind == true ? Sn["blow"]! * H : 0
            for _ in 0..<more(count) {
                let x = r() * (W + 40 + blow), y = r() * H, sway = 6 + r() * 6
                let radius = fixed((w.flake ?? 0.9) + r() * 1.2, 2)
                let begin = "-" + fixed(r() * secs, 2) + "s"
                out.append(E("circle", [("cx", f(x)), ("cy", f(y - H)), ("r", radius), ("fill", "#FFFFFF"), ("opacity", js(Sn["opacity"]!))],
                              [translate("0 0;\(f(sway - blow / 2)) \(f(H / 2));\(f(-blow)) \(f(H))", dur: "\(js(secs))s", begin: begin)]))
            }
        }
        if w.hail == true {
            for _ in 0..<more(Hl.count) {
                let x = r() * W, rr = Hl.size + r() * 1.2, secs = 0.7 + r() * 0.3
                let begin = "-" + fixed(r() * secs, 2) + "s"
                let values = land == .coast ? "0;\(f(H));\(f(H))" : "0;\(f(g.Y(0.86)));\(f(g.Y(0.8)));\(f(g.Y(0.86)))"
                let keyTimes = land == .coast ? "0;0.81;1" : "0;0.7;0.85;1"
                out.append(E("circle", [("cx", f(x)), ("cy", "0"), ("r", fixed(rr, 2)), ("fill", Hl.colour), ("stroke", Hl.edge), ("stroke-width", "0.8")],
                              [E("animate", [("attributeName", "cy"), ("values", values), ("keyTimes", keyTimes), ("dur", fixed(secs, 2) + "s"),
                                             ("begin", begin), ("repeatCount", "indefinite")])]))
            }
        }
        return out
    }

    mutating func ground(_ gc: String, _ far: String) -> [SkyElement] {
        let night = sky.light == .night, layered = sky.light == .twilight || sky.light == .golden
        let H = g.H, G = art.ground
        func Y(_ s: Double) -> Double { g.Y(s) }
        func P(_ pts: [(Double, Double)]) -> String {
            pts.enumerated().map { i, p in "\(i > 0 ? "L" : "M") \(f(W * p.0)) \(f(Y(p.1)))" }.joined(separator: " ")
                + " L \(js(W)) \(f(H)) L 0 \(f(H)) Z"
        }
        func path(_ d: String, _ fill: String, _ extra: [(String, String)] = []) -> SkyElement {
            E("path", [("d", d), ("fill", fill)] + extra)
        }
        switch land {
        case .mountains:
            let ridge = [("stroke-width", "6"), ("stroke-linejoin", "round")]
            return [
                path(P([(0, 0.8), (0.18, 0.56), (0.3, 0.68), (0.46, 0.5), (0.64, 0.72), (0.8, 0.58), (1, 0.74)]), far, [("stroke", far)] + ridge),
                path(P([(0, 0.9), (0.24, 0.76), (0.42, 0.85), (0.64, 0.74), (0.88, 0.87), (1, 0.84)]), gc, [("stroke", gc)] + ridge),
            ]
        case .coast:
            let sea = SkyHex.mix(far, night ? G.sea.night : G.sea.day, G.sea.mix)
            return [
                path("M \(f(W * 0.6)) \(f(Y(0.84))) Q \(f(W * 0.8)) \(f(Y(0.68))) \(js(W)) \(f(Y(0.74))) L \(js(W)) \(f(Y(0.86))) Z", far),
                E("rect", [("y", f(Y(0.84))), ("width", js(W)), ("height", f(H - Y(0.84))), ("fill", sea)]),
                pill(W * 0.12, Y(0.88), W * 0.16, 2, "#FFFFFF", night ? 0.25 : 0.45),
                pill(W * 0.5, Y(0.93), W * 0.22, 2, "#FFFFFF", night ? 0.2 : 0.35),
                path("M 0 \(f(Y(0.9))) Q \(f(W * 0.2)) \(f(Y(0.84))) \(f(W * 0.36)) \(f(H)) L 0 \(f(H)) Z", gc),
            ]
        case .dunes:
            let sand = SkyHex.mix(gc, night ? G.sand.night : G.sand.day, G.sand.mix)
            let sandFar = SkyHex.mix(sand, far, G.sand.farMix ?? 0)
            return [
                path("M 0 \(f(Y(0.84))) Q \(f(W * 0.3)) \(f(Y(0.7))) \(f(W * 0.62)) \(f(Y(0.84))) Q \(f(W * 0.82)) \(f(Y(0.74))) \(js(W)) \(f(Y(0.8))) L \(js(W)) \(f(H)) L 0 \(f(H)) Z", sandFar),
                path("M 0 \(f(Y(0.95))) Q \(f(W * 0.45)) \(f(Y(0.76))) \(js(W)) \(f(Y(0.92))) L \(js(W)) \(f(H)) L 0 \(f(H)) Z", sand),
            ]
        case .city:
            let C = G.city, c = SkyHex.desat(SkyHex.mix(gc, night ? C.night : C.day, C.mix), C.desat), base = Y(C.base)
            var s = [E("rect", [("y", f(base)), ("width", js(W)), ("height", f(H - base)), ("fill", c)])]
            var lit: [(Double, Double, Double)] = []
            for block in C.blocks {
                let X = W * (block.x + (r() - 0.5) * 0.02), Bw = W * block.w, Bh = g.D * block.h
                if Bw >= 12 { lit.append((X, Bw, Bh)) }
                s.append(E("rect", [("x", f(X)), ("y", f(base - Bh)), ("width", f(Bw)), ("height", f(Bh + 1)), ("fill", c)]))
                if block.dome {
                    s.append(path("M \(f(X - 2)) \(f(base - Bh)) a \(f(Bw / 2 + 2)) \(f(Bw / 2 + 2)) 0 0 1 \(f(Bw + 4)) 0 Z", c))
                }
            }
            if (night || sky.light == .twilight) && !lit.isEmpty {
                for _ in 0..<C.lights {
                    let (X, Bw, Bh) = lit[Int((r() * Double(lit.count)).rounded(.down))]
                    let x = X + 3 + r() * (Bw - 8)
                    let y = base - 5 - r() * max(0, Bh - 8)
                    s.append(E("rect", [("x", f(x)), ("y", f(y)), ("width", "2"), ("height", "2"), ("fill", C.light), ("opacity", "0.8")]))
                }
            }
            return s
        case .hills:
            let e = G.arc[0], m = G.arc[1]
            var out: [SkyElement] = []
            if layered {
                out.append(path("M 0 \(f(Y(0.86))) Q \(f(W * 0.35)) \(f(Y(0.74))) \(js(W)) \(f(Y(0.82))) L \(js(W)) \(f(H)) L 0 \(f(H)) Z", far, [("opacity", "0.6")]))
            }
            out.append(path("M 0 \(f(Y(e))) Q \(js(W / 2)) \(f(Y(m))) \(js(W)) \(f(Y(e))) L \(js(W)) \(f(H)) L 0 \(f(H)) Z", gc))
            return out
        }
    }

    func moonPath(_ cx: Double, _ cy: Double, _ r: Double, _ phase: Double) -> String {
        let c = cos(2 * Double.pi * phase), rx = r * abs(c), waxing = phase < 0.5
        let outer = waxing ? 1 : 0
        let inner = waxing ? (c > 0 ? 0 : 1) : (c < 0 ? 0 : 1)
        return "M\(f(cx)) \(f(cy - r))A\(f(r)) \(f(r)) 0 0 \(outer) \(f(cx)) \(f(cy + r))A\(f(rx)) \(f(r)) 0 0 \(inner) \(f(cx)) \(f(cy - r))Z"
    }

    mutating func render(scrim: SkyScrim, id: String, label: String?) -> SkyElement {
        let H = g.H, D = g.D
        let A = art.lanes, B = art.bodies, F = art.fog
        let overlays = sky.overlays
        let has = { (o: Overlay) in overlays.contains(o) }
        let top = sky.gradient[0], mid = sky.gradient[1], bot = sky.gradient[2]
        var out: [SkyElement] = []

        out.append(E("defs", [], [E("linearGradient", [("id", "\(id)-g"), ("x1", "0"), ("y1", "0"), ("x2", "0"), ("y2", "1")], [
            E("stop", [("data-stop", "0"), ("offset", "0"), ("stop-color", top)]),
            E("stop", [("data-stop", "1"), ("offset", "0.55"), ("stop-color", mid)]),
            E("stop", [("data-stop", "2"), ("offset", "1"), ("stop-color", bot)]),
        ])]))
        out.append(E("g", [("data-layer", "sky")], [E("rect", [("width", js(W)), ("height", f(H)), ("fill", "url(#\(id)-g)")])]))

        let hide = w.hideBodies == true
        func bodyX(_ x: Double) -> Double { W * (0.1 + 0.8 * x) }
        let moonOn = has(.moon) && sky.moonX != nil && !hide
        let mx = moonOn ? bodyX(sky.moonX!) : -999
        let my = moonOn ? g.bodyCentre(mx, sky.moonAltitudeDeg) : -999
        if has(.stars) && w.fog == nil && !hide {
            var stars: [SkyElement] = []
            var i = 0
            var y = 10.0
            while y < g.Y(B.starTop) {
                var x = (i % 2 == 1 ? 13.0 : 0) + 6
                i += 1
                while x < W {
                    defer { x += B.starCols }
                    // One chance per cell, nudged inside it, with its own size and brightness (web: sky-svg.ts).
                    if r() > B.stars / 40 { continue }
                    let sx = x + (r() - 0.5) * 0.9 * B.starCols, sy = y + (r() - 0.5) * 0.9 * B.starRows
                    if hypot(sx - mx, sy - my) < S * B.moonR + 10 { continue }
                    let o = fixed(B.starOpacity * (0.6 + r() * 0.4), 2), radius = fixed(0.6 + r() * 0.9, 1)
                    var tw: [SkyElement] = []
                    if r() < 0.3 {
                        let dur = fixed(3 + r() * 3, 1) + "s", begin = "-" + fixed(r() * 5, 1) + "s"
                        tw = [E("animate", [("attributeName", "opacity"), ("values", "\(o);0.3;\(o)"), ("dur", dur), ("begin", begin), ("repeatCount", "indefinite")])]
                    }
                    stars.append(E("circle", [("cx", fixed(sx, 1)), ("cy", fixed(sy, 1)), ("r", radius), ("opacity", o)], tw))
                }
                y += B.starRows
            }
            out.append(E("g", [("data-layer", "stars"), ("fill", "#FFFFFF")], stars))
        }
        if moonOn {
            let R = S * B.moonR
            out.append(E("g", [("data-layer", "moon"), ("data-phase", fixed(sky.moonPhase, 4)), ("data-x", fixed(sky.moonX!, 4)),
                               ("opacity", js(w.fog != nil ? F["sun_dim"]! : 1))], [
                E("circle", [("cx", f(mx)), ("cy", f(my)), ("r", f(R)), ("fill", B.moon), ("opacity", js(B.moonDarkOpacity))]),
                E("path", [("data-moon-lit", ""), ("d", moonPath(mx, my, R, sky.moonPhase)), ("fill", B.moon)]),
            ]))
        }
        if has(.sun), let sx = sky.sunX, !hide {
            let heat = w.heat == true
            let bx = bodyX(sx), by = g.bodyCentre(bx, sky.sunAltitudeDeg)
            let R = S * B.sunR * (heat ? B.heatScale : 1), sunC = (heat ? B.sun["heat"] : B.sun[sky.light.rawValue]) ?? "#FFFFFF"
            var s: [SkyElement] = []
            if heat {
                s.append(E("circle", [("cx", f(bx)), ("cy", f(by)), ("r", f(R * (B.halo + 0.5))), ("fill", "#FFFFFF"), ("opacity", fixed(B.haloOpacity * 0.6, 2))]))
            }
            s.append(E("circle", [("cx", f(bx)), ("cy", f(by)), ("r", f(R * B.halo)), ("fill", "#FFFFFF"), ("opacity", js(B.haloOpacity))]))
            s.append(E("circle", [("cx", f(bx)), ("cy", f(by)), ("r", f(R)), ("fill", sunC)]))
            out.append(E("g", [("data-layer", "sun"), ("data-x", fixed(sx, 4)), ("data-y", f(by)), ("opacity", js(w.fog != nil ? F["sun_dim"]! : 1))], s))
        }

        func band(_ y: Double, _ h: Double, _ op: Double, _ x0: Double, _ dx: Double, _ dur: Double) -> SkyElement {
            E("g", [("opacity", js(op))], [pill(x0, g.Y(y), W + 80 - x0, D * h, sky.fog),
                                           translate("0 0;\(js(dx)) 0;0 0", dur: "\(js(dur))s")])
        }
        let fog = w.fog ?? 0
        if fog == 1 { out.append(E("g", [("data-layer", "fog-back")], [band(0.72, 0.06, F["mist_opacity"]!, -30, -10, 30)])) }
        if fog > 1 {
            out.append(E("g", [("data-layer", "fog-back")], [band(0.5, 0.1, F["fog_opacity"]! * 0.7, 40, 12, 36),
                                                            band(0.68, 0.1, F["fog_opacity"]!, -30, -10, 32)]))
        }

        let pre = precipitation(windy: has(.wind))
        if !pre.isEmpty { out.append(E("g", [("data-layer", "precipitation")], pre)) }

        // Clouds: one loop for all of them (see sky-svg.ts).
        var cloudsOut: [SkyElement] = [], frontOut: [SkyElement] = []
        let inFront = land == .mountains || land == .city
        var boltOut: SkyElement?
        let size = w.size ?? 1
        struct Lane { var lh: Double; var shapes: [CloudShape] }
        let lanes: [Lane] = [(w.up ?? [], A["top"]!, A["split"]!, A["up_scale"]!), (w.low ?? [], A["split"]!, A["bottom"]!, 1.0)].map { kinds, y0, y1, scale in
            let lh = D * (y1 - y0)
            return Lane(lh: lh, shapes: kinds.map { kind in
                var s = cloudShape(kind, size * scale, sky.cloud)
                if s.h > lh { s = cloudShape(kind, size * scale * lh / s.h, sky.cloud) }
                return s
            })
        }
        var ring: [(li: Int, i: Int, s: CloudShape)] = []
        for i in 0..<max(lanes[0].shapes.count, lanes[1].shapes.count) {
            for (li, ln) in lanes.enumerated() where i < ln.shapes.count { ring.append((li, i, ln.shapes[i])) }
        }
        let m = A["margin"]!
        let ringW = ring.isEmpty ? 0 : W + ring.map(\.s.w).max()! + 2 * m
        let step = ringW / Double(max(1, ring.count))
        let edge = A["edge"]!, spare = W - 2 * edge - ring.reduce(0) { $0 + $1.s.w }
        var xs: [Double]
        if ring.count > 1 && spare > 0 {
            let gp = spare / Double(ring.count)
            var at = edge + r() * gp
            xs = ring.map { e in let v = at; at += e.s.w + gp; return v }
        } else {
            let x0 = W * 0.05 + r() * max(0, min(W * 0.5, W * 0.95 - step - W * 0.05))
            xs = ring.indices.map { k in let v = x0 + Double(k) * step; return v >= W ? v - ringW : v }
        }
        var room = Double.infinity
        for (k, e) in ring.enumerated() {
            let nx = (k + 1) % ring.count
            if e.li != ring[nx].li {
                let d = ((xs[nx] - xs[k]).truncatingRemainder(dividingBy: ringW) + ringW).truncatingRemainder(dividingBy: ringW) - e.s.w
                room = min(room, d)
            }
        }
        let swing = room == .infinity ? 0 : A["swing"]! * max(0, room - 4) / 2
        let gap = room < 4 ? max(A["gap"]!, 0.01) : A["gap"]!
        let speed = (w.wind == true ? A["wind_speed"]! : A["speed"]!) * (w.speed ?? 1), dur = ringW / max(0.05, speed)
        let contrast = A["contrast"]!
        let swingSecs = swing > 0.5 && contrast > 0 ? 2 * Double.pi * swing / ((contrast / 2) * speed) : 0
        func sway(_ li: Int) -> [SkyElement] {
            guard swingSecs != 0 else { return [] }
            let v = (0..<25).map { k in "\(f((li == 1 ? -1 : 1) * swing * sin(2 * Double.pi * Double(k) / 24))) 0" }.joined(separator: ";")
            return [translate(v, dur: f(swingSecs) + "s", begin: f(still - swingSecs) + "s")]
        }
        for (k, entry) in ring.enumerated() {
            let (li, i, s) = entry
            let lh = lanes[li].lh, xi = xs[k]
            let free = max(0, lh - s.h - D * gap / 2), away = r() * A["drift"]! * free
            let y = li == 1 ? g.Y(A["split"]!) + D * gap / 2 + away : g.Y(A["split"]!) - D * gap / 2 - s.h - away
            let glide = translate("0 0;\(f(-ringW)) 0", dur: f(dur) + "s", begin: f(still - dur) + "s", glide: true)
            func looped(_ draw: [SkyElement]) -> SkyElement {
                E("g", [], [E("g", [], draw + [E("g", [("transform", "translate(\(f(ringW)) 0)")], draw), glide])] + sway(li))
            }
            let cloud = looped(s.draw(xi, y))
            if li == 1 && inFront { frontOut.append(cloud) } else { cloudsOut.append(cloud) }
            if w.flash == true && li == 1 && i == 0 {
                let T = art.thunder
                let one = E("g", [("transform", "translate(\(f(xi + s.w * 0.45)) \(f(y + s.h * 0.75))) scale(\(js(T.boltScale)))")], [
                    E("path", [("d", T.path), ("fill", T.bolt), ("stroke", T.bolt), ("stroke-width", "2"), ("stroke-linejoin", "round")]),
                ])
                boltOut = E("g", [("data-layer", "bolt"), ("opacity", "0")], [
                    E("animate", [("attributeName", "opacity"), ("values", "0;0;1;0.3;1;0;0"), ("keyTimes", "0;0.4;0.42;0.45;0.47;0.55;1"),
                                  ("dur", "6s"), ("repeatCount", "indefinite")]),
                    looped([one]),
                ])
            }
        }
        if !cloudsOut.isEmpty { out.append(E("g", [("data-layer", "clouds")], cloudsOut)) }
        if w.flash == true {
            let fl = art.thunder.flash
            out.append(E("g", [("data-layer", "flash")], [E("rect", [("width", js(W)), ("height", f(H)), ("fill", art.thunder.flashColour), ("opacity", "0")], [
                E("animate", [("attributeName", "opacity"), ("values", "0;0;\(js(fl));\(fixed(fl / 4, 2));\(fixed(fl * 0.75, 2));0;0"),
                              ("keyTimes", "0;0.4;0.42;0.45;0.47;0.55;1"), ("dur", "6s"), ("repeatCount", "indefinite")]),
            ])]))
        }

        let far = SkyHex.mix(sky.horizon, bot, art.ground.farMix)
        out.append(E("g", [("data-layer", "ground"), ("data-horizon", ""), ("fill", sky.horizon)], ground(sky.horizon, far)))
        if !frontOut.isEmpty { out.append(E("g", [("data-layer", "clouds-front")], frontOut).removing("fill-opacity")) }
        if fog == 1 { out.append(E("g", [("data-layer", "fog-front")], [band(0.86, 0.08, F["mist_opacity"]! * 1.2, W * 0.17, 8, 34)])) }
        if fog > 1 { out.append(E("g", [("data-layer", "fog-front")], [band(0.8, 0.14, F["fog_opacity"]!, W * 0.1, 8, 34)])) }

        var detail: [SkyElement] = []
        let e = art.ground.arc[0], mArc = art.ground.arc[1]
        if w.glaze == true && land == .hills {
            detail.append(E("path", [("d", "M 0 \(f(g.Y(e))) Q \(js(W / 2)) \(f(g.Y(mArc))) \(js(W)) \(f(g.Y(e)))"), ("stroke", art.glaze),
                                     ("stroke-width", "2"), ("fill", "none"), ("opacity", "0.85")]))
        }
        if w.hail == true && land == .hills {
            let n = art.hail.resting
            for i in 0..<n {
                let x = W * (0.06 + Double(i) / Double(n) + (r() - 0.5) * 0.04)
                detail.append(E("circle", [("cx", f(x)), ("cy", f(g.arcY(x) + 2.5)), ("r", fixed(art.hail.size * 0.8, 2)),
                                           ("fill", art.hail.colour), ("stroke", art.hail.edge), ("stroke-width", "0.8")]))
            }
        }
        if w.heat == true {
            for i in 0..<3 {
                let y = g.Y(art.heat["y"]! + Double(i) * 0.035)
                detail.append(E("path", [("d", "M 10 \(f(y)) q 15 -3 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0"),
                                         ("stroke", "#FFFFFF"), ("stroke-width", "1.3"), ("stroke-linecap", "round"), ("fill", "none"),
                                         ("opacity", fixed(max(0, art.heat["shimmer"]! - Double(i) * 0.13), 2))],
                                [translate("0 0;-15 0;0 0", dur: "4s")]))
            }
        }
        if !detail.isEmpty { out.append(E("g", [("data-layer", "ground-detail")], detail)) }
        if let boltOut { out.append(boltOut) }

        if scrim != .none {
            let stops = (scrim == .top ? skyTextScrimTop : skyTextScrim).map { y, a in E("stop", [("offset", js(y)), ("stop-color", "#000000"), ("stop-opacity", js(a))]) }
            out.append(E("defs", [], [E("linearGradient", [("id", "\(id)-scrim"), ("x1", "0"), ("y1", "0"), ("x2", "0"), ("y2", "1")], stops)]))
            out.append(E("g", [("data-layer", "scrim")], [E("rect", [("width", js(W)), ("height", f(H)), ("fill", "url(#\(id)-scrim)")])]))
        }

        let a11y: [(String, String)] = label.map { [("role", "img"), ("aria-label", $0)] } ?? [("aria-hidden", "true")]
        return E("svg", [("data-sky", ""), ("data-weather", sky.weather.rawValue), ("data-light", sky.light.rawValue), ("data-land", land.rawValue),
                         ("xmlns", "http://www.w3.org/2000/svg"), ("viewBox", "0 0 \(js(W)) \(f(H))"),
                         ("preserveAspectRatio", "xMidYMax slice")] + a11y + [("style", "display:block;inline-size:100%;block-size:100%")], out)
    }
}
