import Foundation

// Turns a sky scene (SkyElement tree) into plain drawing data once, and evaluates its SMIL motion at a
// moment: linear keyframes with optional keyTimes, `begin` offsets and indefinite repeats; animated
// translate, opacity and circle cy, the only attributes the web renderer animates. The SwiftUI painter
// in SkyAwayKit draws the result.

/// Absolute path commands; arcs are converted to cubic curves.
public enum SkyPathOp: Equatable, Sendable {
    case move(Double, Double)
    case line(Double, Double)
    case quad(Double, Double, Double, Double)
    case cubic(Double, Double, Double, Double, Double, Double)
    case close
}

public enum SkyPathData {
    /// SVG path data with M, L, H, V, Q, T, C, A and Z, absolute or relative.
    public static func parse(_ d: String) -> [SkyPathOp] {
        var tokens: [Either] = []
        var i = d.startIndex
        while i < d.endIndex {
            let ch = d[i]
            if ch.isLetter && ch != "e" && ch != "E" {
                tokens.append(.command(ch)); i = d.index(after: i)
            } else if ch == "-" || ch == "+" || ch == "." || ch.isNumber {
                var j = d.index(after: i), dot = ch == "."
                while j < d.endIndex {
                    let c = d[j]
                    if c.isNumber { j = d.index(after: j) }
                    else if c == "." && !dot { dot = true; j = d.index(after: j) }
                    else if c == "e" || c == "E" {
                        j = d.index(after: j)
                        if j < d.endIndex, d[j] == "-" || d[j] == "+" { j = d.index(after: j) }
                    } else { break }
                }
                tokens.append(.number(Double(d[i..<j]) ?? 0)); i = j
            } else {
                i = d.index(after: i)
            }
        }

        var ops: [SkyPathOp] = []
        var k = 0, cmd: Character = "M"
        var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0
        var lastQuad: (Double, Double)?
        func num() -> Double {
            defer { k += 1 }
            if k < tokens.count, case let .number(v) = tokens[k] { return v }
            return 0
        }
        func hasNumber() -> Bool { k < tokens.count && { if case .number = tokens[k] { return true }; return false }() }

        while k < tokens.count {
            if case let .command(c) = tokens[k] {
                cmd = c; k += 1
                if c == "Z" || c == "z" { ops.append(.close); cx = sx; cy = sy; lastQuad = nil; continue }
            } else if !hasNumber() { k += 1; continue }
            let rel = cmd.isLowercase
            let ox = rel ? cx : 0, oy = rel ? cy : 0
            var quad: (Double, Double)?
            switch cmd.uppercased() {
            case "M":
                cx = ox + num(); cy = oy + num(); sx = cx; sy = cy
                ops.append(.move(cx, cy))
                cmd = rel ? "l" : "L"
            case "L":
                cx = ox + num(); cy = oy + num(); ops.append(.line(cx, cy))
            case "H":
                cx = ox + num(); ops.append(.line(cx, cy))
            case "V":
                cy = oy + num(); ops.append(.line(cx, cy))
            case "Q":
                let qx = ox + num(), qy = oy + num()
                cx = ox + num(); cy = oy + num()
                ops.append(.quad(qx, qy, cx, cy)); quad = (qx, qy)
            case "T":
                let (qx, qy) = lastQuad.map { (2 * cx - $0.0, 2 * cy - $0.1) } ?? (cx, cy)
                cx = ox + num(); cy = oy + num()
                ops.append(.quad(qx, qy, cx, cy)); quad = (qx, qy)
            case "C":
                let a = ox + num(), b = oy + num(), c = ox + num(), e = oy + num()
                cx = ox + num(); cy = oy + num()
                ops.append(.cubic(a, b, c, e, cx, cy))
            case "A":
                let rx = num(), ry = num(), rot = num(), large = num() != 0, sweep = num() != 0
                let x = ox + num(), y = oy + num()
                ops += arc(from: (cx, cy), rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep, to: (x, y))
                cx = x; cy = y
            default:
                k += 1
            }
            lastQuad = quad
        }
        return ops
    }

    private enum Either { case command(Character), number(Double) }

    /// Endpoint arc to cubic curves (SVG implementation notes, F.6.5).
    static func arc(from p1: (Double, Double), rx: Double, ry: Double, rotation: Double, large: Bool, sweep: Bool,
                    to p2: (Double, Double)) -> [SkyPathOp] {
        if p1 == p2 { return [] }
        var rx = abs(rx), ry = abs(ry)
        if rx == 0 || ry == 0 { return [.line(p2.0, p2.1)] }
        let phi = rotation * .pi / 180, cosP = cos(phi), sinP = sin(phi)
        let dx = (p1.0 - p2.0) / 2, dy = (p1.1 - p2.1) / 2
        let x1p = cosP * dx + sinP * dy, y1p = -sinP * dx + cosP * dy
        let lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
        if lambda > 1 { rx *= lambda.squareRoot(); ry *= lambda.squareRoot() }
        let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        let coef = (large != sweep ? 1.0 : -1.0) * max(0, num / den).squareRoot()
        let cxp = coef * rx * y1p / ry, cyp = -coef * ry * x1p / rx
        let cx = cosP * cxp - sinP * cyp + (p1.0 + p2.0) / 2
        let cy = sinP * cxp + cosP * cyp + (p1.1 + p2.1) / 2
        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
        let theta1 = angle(1, 0, ux, uy)
        var delta = angle(ux, uy, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        let n = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(n), t = 4.0 / 3 * tan(step / 4)
        func map(_ ux: Double, _ uy: Double) -> (Double, Double) {
            (cx + rx * cosP * ux - ry * sinP * uy, cy + rx * sinP * ux + ry * cosP * uy)
        }
        var ops: [SkyPathOp] = []
        for s in 0..<n {
            let a1 = theta1 + Double(s) * step, a2 = a1 + step
            let c1 = map(cos(a1) - t * sin(a1), sin(a1) + t * cos(a1))
            let c2 = map(cos(a2) + t * sin(a2), sin(a2) - t * cos(a2))
            let e = s == n - 1 ? p2 : map(cos(a2), sin(a2))
            ops.append(.cubic(c1.0, c1.1, c2.0, c2.1, e.0, e.1))
        }
        return ops
    }
}

/// One SMIL animation: linear keyframes repeating forever from `begin`.
public struct SkyAnimation: Equatable, Sendable {
    public enum Target: Equatable, Sendable { case translate, opacity, cy }
    public var target: Target
    public var values: [[Double]]
    public var keyTimes: [Double]
    public var dur: Double
    public var begin: Double

    /// The animated value at document time t; nil before `begin` (the element keeps its own value).
    public func value(at t: Double) -> [Double]? {
        guard t >= begin, dur > 0, let first = values.first else { return nil }
        guard values.count > 1 else { return first }
        let p = (t - begin).truncatingRemainder(dividingBy: dur) / dur
        for i in 0..<(values.count - 1) where p <= keyTimes[i + 1] {
            let span = keyTimes[i + 1] - keyTimes[i]
            let u = span > 0 ? (p - keyTimes[i]) / span : 1
            return zip(values[i], values[i + 1]).map { $0 + ($1 - $0) * u }
        }
        return values[values.count - 1]
    }
}

public struct SkyStop: Equatable, Sendable {
    public var offset: Double
    public var hex: String
    public var opacity: Double
}

/// A flat colour or a vertical gradient over the shape's bounds.
public enum SkyPaint: Equatable, Sendable {
    case color(String, Double)
    case gradient([SkyStop])
}

public struct SkyStroke: Equatable, Sendable {
    public var hex: String
    public var width: Double
    public var opacity: Double
    public var roundCap: Bool
    public var roundJoin: Bool
}

public struct SkyDrawNode: Sendable {
    public enum Shape: Equatable, Sendable {
        case rect(x: Double, y: Double, w: Double, h: Double, rx: Double)
        case circle(cx: Double, cy: Double, r: Double)
        case line(x1: Double, y1: Double, x2: Double, y2: Double)
        case path([SkyPathOp])
    }

    /// nil for a group.
    public var shape: Shape?
    public var children: [SkyDrawNode] = []
    public var translate: (Double, Double) = (0, 0)
    public var scale: Double = 1
    public var opacity: Double = 1
    public var fill: SkyPaint?
    public var stroke: SkyStroke?
    public var animations: [SkyAnimation] = []

    /// Translation at time t: an animated translate replaces the element's own transform (no `additive`).
    public func translation(at t: Double) -> (x: Double, y: Double, scale: Double) {
        if let v = animations.first(where: { $0.target == .translate })?.value(at: t) {
            return (v[0], v.count > 1 ? v[1] : 0, 1)
        }
        return (translate.0, translate.1, scale)
    }

    public func opacity(at t: Double) -> Double {
        animations.first(where: { $0.target == .opacity })?.value(at: t)?.first ?? opacity
    }

    public func shape(at t: Double) -> Shape? {
        if case let .circle(cx, cy, r) = shape, let v = animations.first(where: { $0.target == .cy })?.value(at: t)?.first {
            return .circle(cx: cx, cy: v, r: r)
        }
        return shape
    }
}

/// A scene ready to draw: design-unit size and the node tree.
public struct SkyDrawing: Sendable {
    public var width: Double
    public var height: Double
    public var root: SkyDrawNode

    public init(_ svg: SkyElement) {
        let box = (svg["viewBox"] ?? "0 0 280 420").split(separator: " ").compactMap { Double($0) }
        width = box.count == 4 ? box[2] : 280
        height = box.count == 4 ? box[3] : 420
        var gradients: [String: [SkyStop]] = [:]
        Self.collectGradients(svg, into: &gradients)
        root = Self.node(svg, inheritedFill: nil, gradients: gradients) ?? SkyDrawNode()
    }

    private static func collectGradients(_ e: SkyElement, into out: inout [String: [SkyStop]]) {
        if e.name == "linearGradient", let id = e["id"] {
            out[id] = e.children.filter { $0.name == "stop" }.map {
                SkyStop(offset: Double($0["offset"] ?? "0") ?? 0, hex: $0["stop-color"] ?? "#000000",
                        opacity: Double($0["stop-opacity"] ?? "1") ?? 1)
            }
        }
        e.children.forEach { collectGradients($0, into: &out) }
    }

    private static func number(_ e: SkyElement, _ key: String, _ fallback: Double = 0) -> Double {
        e[key].flatMap(Double.init) ?? fallback
    }

    private static func paint(_ value: String?, opacity: Double, gradients: [String: [SkyStop]]) -> SkyPaint? {
        guard let value, value != "none" else { return nil }
        if value.hasPrefix("url(#") {
            let id = String(value.dropFirst(5).dropLast())
            return gradients[id].map { .gradient($0) }
        }
        return .color(value, opacity)
    }

    static func animation(_ e: SkyElement) -> SkyAnimation? {
        let target: SkyAnimation.Target
        switch (e.name, e["attributeName"]) {
        case ("animateTransform", "transform"): target = .translate
        case ("animate", "opacity"): target = .opacity
        case ("animate", "cy"): target = .cy
        default: return nil
        }
        let values = (e["values"] ?? "").split(separator: ";").map {
            $0.split(separator: " ").compactMap { Double($0) }
        }
        guard !values.isEmpty else { return nil }
        let keyTimes = e["keyTimes"]?.split(separator: ";").compactMap { Double($0) }
            ?? values.indices.map { values.count > 1 ? Double($0) / Double(values.count - 1) : 0 }
        func seconds(_ s: String?) -> Double { s.flatMap { Double($0.hasSuffix("s") ? String($0.dropLast()) : $0) } ?? 0 }
        return SkyAnimation(target: target, values: values, keyTimes: keyTimes, dur: seconds(e["dur"]), begin: seconds(e["begin"]))
    }

    private static func node(_ e: SkyElement, inheritedFill: String?, gradients: [String: [SkyStop]]) -> SkyDrawNode? {
        var n = SkyDrawNode()
        let fillValue = e["fill"] ?? inheritedFill
        n.opacity = number(e, "opacity", 1)
        n.animations = e.children.compactMap(animation)
        if let t = e["transform"] {
            let nums = t.split(whereSeparator: { "(), ".contains($0) }).compactMap { Double($0) }
            if nums.count >= 2 { n.translate = (nums[0], nums[1]) }
            if t.contains("scale"), nums.count >= 3 { n.scale = nums[2] }
        }
        switch e.name {
        case "svg", "g":
            n.children = e.children.compactMap { node($0, inheritedFill: fillValue, gradients: gradients) }
            return n
        case "rect":
            n.shape = .rect(x: number(e, "x"), y: number(e, "y"), w: number(e, "width"), h: number(e, "height"), rx: number(e, "rx"))
        case "circle":
            n.shape = .circle(cx: number(e, "cx"), cy: number(e, "cy"), r: number(e, "r"))
        case "line":
            n.shape = .line(x1: number(e, "x1"), y1: number(e, "y1"), x2: number(e, "x2"), y2: number(e, "y2"))
        case "path":
            n.shape = .path(SkyPathData.parse(e["d"] ?? ""))
        default:
            return nil
        }
        // SVG default fill is black; lines have no area to fill.
        n.fill = e.name == "line" ? nil : paint(fillValue ?? "#000000", opacity: number(e, "fill-opacity", 1), gradients: gradients)
        if let s = e["stroke"], s != "none" {
            n.stroke = SkyStroke(hex: s, width: number(e, "stroke-width", 1), opacity: 1,
                                 roundCap: e["stroke-linecap"] == "round", roundJoin: e["stroke-linejoin"] == "round")
        }
        return n
    }
}
