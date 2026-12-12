import XCTest
@testable import SkyAwayCore

/// The Swift sky scene matches the web renderer's SVG (fixtures/sky-scenes, tools/gen-sky-scenes.ts):
/// same elements in the same order, same attributes, numbers within a rounding step.
final class SkySceneTests: XCTestCase {
    static let art: SkyArt = try! SkyArt(data: TestSupport.data("assets/sky/sky.v3.json"))

    struct Scene: Decodable {
        struct View: Decodable {
            var gradient: [String]
            var horizon: String
            var overlays: [String]
            var weather: String
            var light: String
            var cloud: String
            var cloud_grey: String
            var fog: String
            var sun_x: Double?
            var sun_altitude_deg: Double
            var moon_x: Double?
            var moon_altitude_deg: Double
            var moon_phase: Double
        }
        struct Options: Decodable {
            var shape: String
            var land: String
            var seed: Int
            /// true, false or "top" (web `scrim`).
            var scrim: SkyScrim
            enum CodingKeys: String, CodingKey { case shape, land, seed, scrim }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                shape = try c.decode(String.self, forKey: .shape)
                land = try c.decode(String.self, forKey: .land)
                seed = try c.decode(Int.self, forKey: .seed)
                if let flag = try? c.decode(Bool.self, forKey: .scrim) { scrim = flag ? .card : .none }
                else { scrim = try c.decode(String.self, forKey: .scrim) == "top" ? .top : .none }
            }
        }
        var name: String
        var view: View
        var options: Options
        var svg: String
    }

    static func scenes() throws -> [Scene] {
        struct File: Decodable { var scenes: [Scene] }
        return try JSONDecoder().decode(File.self, from: TestSupport.data("fixtures/sky-scenes/scenes.v1.json")).scenes
    }

    static func build(_ s: Scene) -> SkyElement {
        let v = s.view
        let view = SkyView(gradient: v.gradient, horizon: v.horizon, overlays: v.overlays.compactMap(Overlay.init(rawValue:)),
                           weather: SkyWeather(rawValue: v.weather)!, light: SkyLight(rawValue: v.light)!, cloud: v.cloud,
                           cloudGrey: v.cloud_grey, fog: v.fog, sunX: v.sun_x, sunAltitudeDeg: v.sun_altitude_deg,
                           moonX: v.moon_x, moonAltitudeDeg: v.moon_altitude_deg, moonPhase: v.moon_phase)
        return SkyScene.build(view, art: art, shape: s.options.shape == "wide" ? .wide : .tall,
                              land: SkyLand(rawValue: s.options.land)!, seed: s.options.seed, scrim: s.options.scrim)
    }

    func testScenesMatchTheWebRenderer() throws {
        let scenes = try Self.scenes()
        XCTAssertGreaterThanOrEqual(scenes.count, 40)
        XCTAssertTrue(scenes.contains { $0.options.scrim == .top })
        for s in scenes {
            let web = try XCTUnwrap(MiniSVG.parse(s.svg), s.name)
            var problems: [String] = []
            compare(Self.build(s), web, path: s.name, problems: &problems)
            XCTAssert(problems.isEmpty, problems.prefix(5).joined(separator: "\n"))
        }
    }

    func testComparisonNoticesADifferentSeed() throws {
        var s = try XCTUnwrap(Self.scenes().first { $0.name == "thunder_city_night" })
        let web = try XCTUnwrap(MiniSVG.parse(s.svg))
        s.options.seed += 1
        var problems: [String] = []
        compare(Self.build(s), web, path: s.name, problems: &problems)
        XCTAssertFalse(problems.isEmpty)
    }

    func testEveryWeatherAndLandAppears() throws {
        let scenes = try Self.scenes()
        XCTAssertEqual(Set(scenes.map(\.view.weather)), Set(SkyWeather.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(scenes.map(\.options.land)), Set(SkyLand.allCases.map(\.rawValue)))
    }

    func testDrawingReadsTheScene() throws {
        let s = try XCTUnwrap(Self.scenes().first { $0.name == "thunder_city_night" })
        let drawing = SkyDrawing(Self.build(s))
        XCTAssertEqual(drawing.width, 280)
        XCTAssertEqual(drawing.height, 168)
        let layers = drawing.root.children
        XCTAssertFalse(layers.isEmpty)
        // The sky rect is painted with the three-stop gradient.
        guard case let .gradient(stops)? = layers[0].children[0].fill else { return XCTFail("sky gradient") }
        XCTAssertEqual(stops.map(\.hex), s.view.gradient)
    }

    func testAnimationKeyframes() {
        let a = SkyAnimation(target: .opacity, values: [[0], [0], [1], [0]], keyTimes: [0, 0.4, 0.5, 1], dur: 10, begin: 0)
        XCTAssertEqual(a.value(at: 3)?[0], 0)
        XCTAssertEqual(a.value(at: 4.5)![0], 0.5, accuracy: 1e-9)
        XCTAssertEqual(a.value(at: 5)![0], 1, accuracy: 1e-9)
        XCTAssertEqual(a.value(at: 7.5)![0], 0.5, accuracy: 1e-9)
        XCTAssertEqual(a.value(at: 14.5)![0], 0.5, accuracy: 1e-9) // repeats
        let late = SkyAnimation(target: .translate, values: [[0, 0], [-100, 0]], keyTimes: [0, 1], dur: 100, begin: 2.6 - 100)
        XCTAssertEqual(late.value(at: 2.6)![0], 0, accuracy: 1e-9) // the still frame is the laid-out position
        XCTAssertEqual(late.value(at: 52.6)![0], -50, accuracy: 1e-9)
        let delayed = SkyAnimation(target: .translate, values: [[0, 0], [5, 0]], keyTimes: [0, 1], dur: 1, begin: 3)
        XCTAssertNil(delayed.value(at: 2))
    }

    func testPathData() {
        XCTAssertEqual(SkyPathData.parse("M 10 0 L 20 -5 Z"), [.move(10, 0), .line(20, -5), .close])
        XCTAssertEqual(SkyPathData.parse("M 10 5 q 15 -3 30 0 t 30 0"),
                       [.move(10, 5), .quad(25, 2, 40, 5), .quad(55, 8, 70, 5)])
        // Half circle from top to bottom through the right, then back on a straight terminator (rx 0).
        let half = SkyPathData.parse("M10.0 0.0A10.0 10.0 0 0 1 10.0 20.0A0.0 10.0 0 0 0 10.0 0.0Z")
        guard case let .cubic(_, _, _, _, x, y)? = half.dropFirst().first else { return XCTFail("arc") }
        XCTAssertEqual(x, 20, accuracy: 1e-9)
        XCTAssertEqual(y, 10, accuracy: 1e-9)
        XCTAssertEqual(half[half.count - 2], .line(10, 0))
        // Relative arc (the city dome): ends 24 to the right.
        let dome = SkyPathData.parse("M 0 50 a 12.0 12.0 0 0 1 24.0 0 Z")
        guard case let .cubic(_, _, _, _, ex, ey) = dome[dome.count - 2] else { return XCTFail("dome") }
        XCTAssertEqual(ex, 24, accuracy: 1e-9)
        XCTAssertEqual(ey, 50, accuracy: 1e-9)
    }

    func testHighBodyShade() {
        func view(_ weather: SkyWeather = .clear, with overlays: [Overlay], sun: Double = 0, moon: Double = 0) -> SkyView {
            SkyView(gradient: ["#2069BC", "#4A96DD", "#8BC1EC"], horizon: "#2C6A4C", overlays: overlays, weather: weather,
                    light: .day, cloud: "#FFFFFF", cloudGrey: "#CCCCCC", fog: "#DDDDDD", sunX: 0.8, sunAltitudeDeg: sun,
                    moonX: 0.3, moonAltitudeDeg: moon, moonPhase: 0.5)
        }
        let art = Self.art
        func shade(_ v: SkyView) -> Double { SkyScene.highBodyShade(v, art: art, shape: .wide) }
        XCTAssertEqual(shade(view(with: [], sun: 60)), 0, "no sun or moon drawn")
        XCTAssertEqual(shade(view(with: [.sun], sun: 2)), 0, "a low sun stays below the text")
        XCTAssertEqual(shade(view(with: [.sun], sun: 60)), 1, "a high sun sits behind the text")
        XCTAssertEqual(shade(view(with: [.moon], moon: 60)), 1, "a high moon counts too")
        XCTAssertEqual(shade(view(.overcast, with: [.sun], sun: 60)), 0, "the weather hides the sun")
        let mid = shade(view(with: [.sun], sun: 30))
        XCTAssertGreaterThan(mid, 0)
        XCTAssertLessThan(mid, 1)
        XCTAssertEqual(shade(view(with: [.sun, .moon], sun: 2, moon: 60)), 1, "the highest body decides")
    }

    func testSeedsWrapLikeJavaScript() {
        var a = SkyRandom(seed: 1)
        XCTAssertEqual(String(format: "%.6f", a.next()), "0.627074")
        XCTAssertEqual(String(format: "%.6f", a.next()), "0.002736")
        XCTAssertEqual(String(format: "%.6f", a.next()), "0.527447")
    }

    // MARK: comparison

    private func compare(_ a: SkyElement, _ b: SkyElement, path: String, problems: inout [String]) {
        let here = "\(path)/\(a.name)"
        guard a.name == b.name else { problems.append("\(here): element \(a.name) vs \(b.name)"); return }
        let ak = Set(a.attrs.map(\.0)), bk = Set(b.attrs.map(\.0))
        if ak != bk { problems.append("\(here): attributes \(ak.sorted()) vs \(bk.sorted())") }
        for (k, v) in a.attrs { if let w = b[k], !Self.same(v, w) { problems.append("\(here)@\(k): \(v) vs \(w)") } }
        guard a.children.count == b.children.count else {
            problems.append("\(here): \(a.children.count) children vs \(b.children.count)"); return
        }
        for (i, (x, y)) in zip(a.children, b.children).enumerated() { compare(x, y, path: "\(here)[\(i)]", problems: &problems) }
    }

    /// Same text, numbers within a rounding step of one decimal (JS and printf round ties differently).
    static func same(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let (ta, na) = split(a), (tb, nb) = split(b)
        return ta == tb && na.count == nb.count && zip(na, nb).allSatisfy { abs($0 - $1) <= 0.11 }
    }

    private static func split(_ s: String) -> (String, [Double]) {
        var text = "", nums: [Double] = [], cur = ""
        func flush() { if !cur.isEmpty { nums.append(Double(cur) ?? .nan); text += "#"; cur = "" } }
        for ch in s {
            if ch.isNumber || ch == "." || (ch == "-" && cur.isEmpty) { cur.append(ch) } else { flush(); text.append(ch) }
        }
        flush()
        return (text, nums)
    }
}

/// Just enough of an SVG parser for the web renderer's output.
enum MiniSVG {
    static func parse(_ s: String) -> SkyElement? {
        let chars = Array(s)
        var i = 0
        var stack: [SkyElement] = [SkyElement("#root")]
        while i < chars.count {
            guard chars[i] == "<" else { i += 1; continue }
            i += 1
            if chars[i] == "/" {
                while chars[i] != ">" { i += 1 }
                i += 1
                let done = stack.removeLast()
                stack[stack.count - 1].children.append(done)
                continue
            }
            var name = ""
            while !" />".contains(chars[i]) { name.append(chars[i]); i += 1 }
            var e = SkyElement(name)
            while true {
                while chars[i] == " " { i += 1 }
                if chars[i] == "/" { i += 2; stack[stack.count - 1].children.append(e); break }
                if chars[i] == ">" { i += 1; stack.append(e); break }
                var key = ""
                while !" =/>".contains(chars[i]) { key.append(chars[i]); i += 1 }
                var value = ""
                if chars[i] == "=" {
                    i += 2
                    while chars[i] != "\"" { value.append(chars[i]); i += 1 }
                    i += 1
                }
                e.attrs.append((key, value.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")))
            }
        }
        return stack.first?.children.first
    }
}
