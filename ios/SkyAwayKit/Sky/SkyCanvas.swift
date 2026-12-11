// SwiftUI sky renderer, a port of web/src/lib/sky-svg.ts. It draws exactly what `computeSky` decided
// (gradient stops, horizon colour, overlays, sun_x, moon_x, altitudes, moon phase); there is no sky
// logic here, only screen positions and cosmetic shapes from /assets/sky.
//
// Visual direction ("atmospheric minimalism"): no outlines, soft gradients, few simple shapes.
// Layer order: sky, sun/moon, stars, back clouds, front clouds, gusts, precipitation, fog, horizon.
// Motion: slow seamless loops (clouds 16-22 s, snow 9 s, rain 1.6 s, sun halo 6 s), transform and
// opacity only; none under reduced motion and none in widgets (static frame when `time` is nil).
// Wind and storm follow the sky v3 rules (`SkyAir`): long thin clouds that move faster, rain slanted
// further (storm: almost sideways), dark racing storm clouds and gust streaks. Under Reduce Motion
// they keep their shapes and slant but stand still.
import SwiftUI

/// One sky frame. `time` is an animation clock in seconds; nil draws the static frame.
public struct SkyCanvas: View {
    public var sky: SkyExpected
    public var shape: SkyShape
    public var scrim: Bool
    public var time: TimeInterval?

    public init(sky: SkyExpected, shape: SkyShape = .tall, scrim: Bool = false, time: TimeInterval? = nil) {
        self.sky = sky
        self.shape = shape
        self.scrim = scrim
        self.time = time
    }

    public var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            SkyPainter(sky: sky, geometry: .of(shape), shape: shape, scrim: scrim, time: time).draw(in: &context, size: size)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Animated sky that respects the reduced-motion setting. Give it an accessibility label at the
/// call site (the panel's "Name, City, HH:mm, N degrees, summary", NFR-005).
public struct AnimatedSky: View {
    public var sky: SkyExpected
    public var shape: SkyShape
    public var scrim: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(sky: SkyExpected, shape: SkyShape = .tall, scrim: Bool = false) {
        self.sky = sky
        self.shape = shape
        self.scrim = scrim
    }

    public var body: some View {
        if reduceMotion {
            SkyCanvas(sky: sky, shape: shape, scrim: scrim)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                SkyCanvas(sky: sky, shape: shape, scrim: scrim, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }
}

struct SkyPainter {
    let sky: SkyExpected
    let geometry: SkyGeometry
    let shape: SkyShape
    let scrim: Bool
    let time: TimeInterval?

    private static let seed: UInt32 = 0x5eed
    private var assets: SkyAssets { .shared }

    // MARK: motion helpers

    /// Ease-in-out value for a CSS `alternate` loop: 0 -> 1 -> 0, `duration` per half cycle.
    private func alternate(_ duration: Double, delay: Double = 0, reverse: Bool = false) -> Double? {
        guard let time else { return nil }
        let t = max(0, time - delay)
        let cycle = Int((t / duration).rounded(.down))
        var u = (t - Double(cycle) * duration) / duration
        if cycle % 2 == 1 { u = 1 - u }
        if reverse { u = 1 - u }
        return (1 - cos(.pi * u)) / 2
    }

    private func linearLoop(_ duration: Double) -> Double {
        guard let time else { return 0 }
        return time.truncatingRemainder(dividingBy: duration) / duration
    }

    // MARK: drawing

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let g = geometry
        // "xMidYMax slice": fill the view, keep the bottom (hill) edge, centre horizontally.
        let scale = max(size.width / g.w, size.height / g.h)
        context.translateBy(x: (size.width - g.w * scale) / 2, y: size.height - g.h * scale)
        context.scaleBy(x: scale, y: scale)

        var rng = SkyRandom(seed: Self.seed)
        let has = { (o: Overlay) in sky.overlays.contains(o) }
        let mid = sky.gradient.count > 1 ? sky.gradient[1] : sky.gradient.first ?? "#000000"
        let sunUp = sky.sunAltitudeDeg > 0
        let air = SkyAir.of(sky.overlays)

        drawGradient(&context)
        if has(.sun), let x = sky.sunX { drawSun(&context, xFraction: x) }
        if has(.moon), let x = sky.moonX { drawMoon(&context, xFraction: x) }
        if has(.stars) { drawStars(&context, rng: &rng) }
        for kind in ["clouds_light", "clouds_heavy"] where sky.overlays.contains(where: { $0.rawValue == kind }) {
            drawClouds(&context, kind: kind, back: true, mid: mid, sunUp: sunUp, air: air)
            drawClouds(&context, kind: kind, back: false, mid: mid, sunUp: sunUp, air: air)
        }
        drawGusts(&context, air: air, rng: &rng)
        if has(.rain) { drawRain(&context, air: air, rng: &rng) }
        if has(.snow) { drawSnow(&context, rng: &rng) }
        if has(.fog) { drawFog(&context, mid: mid, sunUp: sunUp) }
        drawHill(&context)
        if scrim { drawScrim(&context) }
    }

    private func drawGradient(_ context: inout GraphicsContext) {
        let g = geometry
        let colors = sky.gradient.map { SkyColor.color($0) }
        let stops = colors.enumerated().map { i, c in
            Gradient.Stop(color: c, location: colors.count > 1 ? Double(i) / Double(colors.count - 1) : 0)
        }
        context.fill(Path(CGRect(x: 0, y: 0, width: g.w, height: g.h)),
                     with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.horizonY)))
    }

    private func drawSun(_ context: inout GraphicsContext, xFraction: Double) {
        let g = geometry
        let x = g.bodyX(xFraction)
        let y = g.bodyCentreY(altitude: sky.sunAltitudeDeg, x: x / g.w)
        let centre = CGPoint(x: x, y: y)
        let breathe = alternate(6)
        let glowScale = 1 + 0.08 * (breathe ?? 0)
        var glow = context
        glow.opacity = breathe.map { 0.75 + 0.25 * $0 } ?? 1
        let r = 96 * glowScale
        glow.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                  with: .radialGradient(Gradient(stops: [
                      .init(color: SkyColor.color("#FFF1B8", opacity: 0.6), location: 0),
                      .init(color: SkyColor.color("#FFF1B8", opacity: 0), location: 1),
                  ]), center: centre, startRadius: 0, endRadius: r))
        context.fill(Path(ellipseIn: CGRect(x: x - 22, y: y - 22, width: 44, height: 44)), with: .color(SkyColor.color("#FFF6D6")))
    }

    private func drawMoon(_ context: inout GraphicsContext, xFraction: Double) {
        let g = geometry
        let cx = g.bodyX(xFraction)
        let cy = g.bodyCentreY(altitude: sky.moonAltitudeDeg, x: cx / g.w)
        let breathe = alternate(8)
        var glow = context
        glow.opacity = breathe.map { 0.75 + 0.25 * $0 } ?? 1
        let gr = 64 * (1 + 0.08 * (breathe ?? 0))
        glow.fill(Path(ellipseIn: CGRect(x: cx - gr, y: cy - gr, width: 2 * gr, height: 2 * gr)),
                  with: .radialGradient(Gradient(stops: [
                      .init(color: SkyColor.color("#F2F0E4", opacity: 0.28), location: 0),
                      .init(color: SkyColor.color("#F2F0E4", opacity: 0), location: 1),
                  ]), center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: gr))
        let r = 18.0
        context.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)),
                     with: .color(SkyColor.color("#F2F0E4", opacity: 0.14)))
        context.fill(Self.moonLitPath(cx: cx, cy: cy, r: r, phase: sky.moonPhase), with: .color(SkyColor.color("#F4F1E6")))
    }

    /// Lit part of the moon: phase 0 = new, 0.5 = full. Outer limb on the lit side, terminator a half
    /// ellipse whose width follows cos(2 pi phase) (same shape as the web renderer's arcs).
    static func moonLitPath(cx: Double, cy: Double, r: Double, phase: Double) -> Path {
        let c = cos(2 * .pi * phase)
        let rx = r * abs(c)
        let outer: Double = phase < 0.5 ? 1 : -1
        let inner: Double = outer * (c >= 0 ? 1 : -1)
        let steps = 48
        var path = Path()
        for i in 0...steps {
            let th = Double.pi * Double(i) / Double(steps)
            let p = CGPoint(x: cx + outer * r * sin(th), y: cy - r * cos(th))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        for i in stride(from: steps, through: 0, by: -1) {
            let th = Double.pi * Double(i) / Double(steps)
            path.addLine(to: CGPoint(x: cx + inner * rx * sin(th), y: cy - r * cos(th)))
        }
        path.closeSubpath()
        return path
    }

    private func drawStars(_ context: inout GraphicsContext, rng: inout SkyRandom) {
        let g = geometry
        for group in 0..<2 {
            var layer = context
            if let p = alternate(group == 0 ? 7 : 11, delay: group == 0 ? 0 : -3) {
                layer.opacity = 0.55 + 0.45 * p
            }
            for _ in 0..<34 {
                let r = 0.6 + rng.next() * 1.1
                let x = rng.next() * g.w
                let y = rng.next() * (g.horizonY - 90)
                let opacity = 0.45 + rng.next() * 0.5
                layer.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                           with: .color(.white.opacity(opacity)))
            }
        }
    }

    private func drawClouds(_ context: inout GraphicsContext, kind: String, back: Bool, mid: String, sunUp: Bool, air: SkyAir) {
        let g = geometry
        let layouts = shape == .wide ? assets.clouds.layoutsWide : assets.clouds.layouts
        guard let layout = layouts[kind], !layout.isEmpty else { return }
        // Listed back to front: the first half is the back layer, the rest the front layer.
        let split = (layout.count + 1) / 2
        let range = back ? 0..<split : split..<layout.count
        for i in range {
            let item = layout[i]
            guard let cloud = assets.clouds.shapes[item.shape], let tone = assets.clouds.tones[item.tone] else { continue }
            let scale = item.w * g.w / cloud.boxW
            var fill = SkyColor.towardsWhite(mid, sunUp ? tone.day : tone.night)
            if air == .storm { fill = SkyColor.mix(fill, SkyAir.stormGrey, SkyAir.stormDark) }
            // Wind clouds are long and thin: stretched around their own centre, so they stay in place.
            let (sx, sy) = air == .calm ? (scale, scale) : (scale * SkyAir.stretch, scale * SkyAir.thin)
            let x = item.x * g.w - item.w * g.w * (sx / scale - 1) / 2
            // Drift (asset `motion`): up to 3% of the width, 16-22 s, alternating direction, back slower.
            // Wind and storm drift further and faster.
            let duration = (back ? 20 + Double(i % 2) * 2 : 16 + Double(i % 2) * 2) * air.drift.pace
            let dx = air.drift.share * g.w
            let drift = alternate(duration, reverse: i % 2 == 1).map { -dx + 2 * dx * $0 } ?? 0
            var layer = context
            layer.opacity = item.opacity
            layer.translateBy(x: x + drift, y: item.y * g.horizonY)
            layer.scaleBy(x: sx, y: sy)
            layer.fill(SVGPath.parse(cloud.d), with: .color(SkyColor.color(fill)))
        }
    }

    /// A vertical tile of drops, repeated and slid by exactly one tile for a seamless loop. With
    /// `slant` (dx per dy) the rows shift sideways too: each row sits where the row above it ends up
    /// after one loop, drawn three times side by side so the whole width stays covered.
    private func drawFalling(_ context: inout GraphicsContext, tile: Double, duration: Double, slant: Double = 0,
                             draw: (inout GraphicsContext, Double, Double) -> Void) {
        let g = geometry
        let progress = linearLoop(duration)
        var y = -tile
        while y < g.horizonY + tile {
            if slant == 0 {
                draw(&context, 0, y + progress * tile)
            } else {
                let raw = (-slant * y).truncatingRemainder(dividingBy: g.w)
                let ox = (raw + g.w).truncatingRemainder(dividingBy: g.w)
                for x in [ox - g.w, ox, ox + g.w] { draw(&context, x - progress * slant * tile, y + progress * tile) }
            }
            y += tile
        }
    }

    /// Thin streaks of air gliding right to left; drawn twice, one sky width apart, for a seamless loop.
    private func drawGusts(_ context: inout GraphicsContext, air: SkyAir, rng: inout SkyRandom) {
        guard let gusts = air.gusts else { return }
        let g = geometry
        let shift = -linearLoop(gusts.seconds) * g.w
        let colour = SkyColor.color(gusts.colour, opacity: gusts.opacity)
        for i in 0..<gusts.count {
            let w = g.w * (0.22 + rng.next() * 0.16)
            let y = g.horizonY * (0.18 + 0.6 * (Double(i) + rng.next() * 0.6) / Double(gusts.count))
            let x = rng.next() * g.w
            for ox in [0, g.w] {
                let rect = CGRect(x: x + ox + shift, y: y, width: w, height: 3)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(colour))
            }
        }
    }

    private func drawRain(_ context: inout GraphicsContext, air: SkyAir, rng: inout SkyRandom) {
        let g = geometry
        let tile = 120.0
        var drops: [(Double, Double)] = []
        for _ in 0..<air.rainCount { drops.append((rng.next() * g.w, rng.next() * tile)) }
        let colour = SkyColor.color("#DCE6F2", opacity: 0.5)
        let slant = air.rainSlant
        // Calm rain keeps its streak slant and falls straight; wind and storm rain falls along its slant.
        drawFalling(&context, tile: tile, duration: 1.6, slant: air == .calm ? 0 : slant) { ctx, dx, dy in
            var path = Path()
            for (x, y) in drops {
                path.move(to: CGPoint(x: x + dx, y: y + dy))
                path.addLine(to: CGPoint(x: x + dx - slant * 16, y: y + dy + 16))
            }
            ctx.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }

    private func drawSnow(_ context: inout GraphicsContext, rng: inout SkyRandom) {
        let g = geometry
        let tile = 160.0
        var flakes: [(x: Double, y: Double, r: Double, o: Double)] = []
        for _ in 0..<30 {
            let x = rng.next() * g.w
            let y = rng.next() * tile
            let r = 1 + rng.next() * 1.8
            let o = 0.6 + rng.next() * 0.35
            flakes.append((x, y, r, o))
        }
        drawFalling(&context, tile: tile, duration: 9) { ctx, _, dy in
            for f in flakes {
                ctx.fill(Path(ellipseIn: CGRect(x: f.x - f.r, y: f.y + dy - f.r, width: 2 * f.r, height: 2 * f.r)),
                         with: .color(.white.opacity(f.o)))
            }
        }
    }

    private func drawFog(_ context: inout GraphicsContext, mid: String, sunUp: Bool) {
        let g = geometry
        let tone = assets.clouds.tones["bright"] ?? SkyAssets.Tone(day: 0.88, night: 0.22)
        let tint = SkyColor.towardsWhite(mid, sunUp ? tone.day : tone.night)
        let bands: [(y: Double, h: Double, opacity: Double, dx: Double, dur: Double)] = [
            (g.horizonY - 150, 190, 0.8, 30, 20),
            (g.horizonY - 70, 120, 0.7, 22, 16),
        ]
        for band in bands {
            let drift = alternate(band.dur).map { -band.dx + 2 * band.dx * $0 } ?? 0
            var layer = context
            layer.opacity = band.opacity
            let rect = CGRect(x: -60 + drift, y: band.y, width: g.w + 120, height: band.h)
            layer.fill(Path(rect), with: .linearGradient(Gradient(stops: [
                .init(color: SkyColor.color(tint, opacity: 0), location: 0),
                .init(color: SkyColor.color(tint, opacity: 0.7), location: 0.5),
                .init(color: SkyColor.color(tint, opacity: 0), location: 1),
            ]), startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
        }
    }

    private func drawHill(_ context: inout GraphicsContext) {
        let g = geometry
        let hill = assets.hill
        var layer = context
        layer.translateBy(x: 0, y: g.hillTop)
        layer.scaleBy(x: g.w / hill.boxW, y: g.hillH / hill.boxH)
        layer.fill(SVGPath.parse(hill.d), with: .color(SkyColor.color(sky.horizon)))
    }

    private func drawScrim(_ context: inout GraphicsContext) {
        let g = geometry
        let stops = skyTextScrim.map { Gradient.Stop(color: .black.opacity($0.1), location: $0.0) }
        context.fill(Path(CGRect(x: 0, y: 0, width: g.w, height: g.h)),
                     with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.h)))
    }
}
