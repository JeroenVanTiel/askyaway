import Foundation

/// The shared rendering assets in /assets/sky (clouds.v1.json, horizon.v1.json), bundled into
/// MeanwhileKit. The web and Android renderers draw from the same files.
public struct SkyAssets: Sendable {
    public struct Hill: Decodable, Sendable {
        public var boxW: Double
        public var boxH: Double
        public var d: String
        /// Hill box height as a fraction of the panel height.
        public var height: Double
        enum CodingKeys: String, CodingKey { case boxW = "box_w", boxH = "box_h", d, height }
    }

    public struct CloudShape: Decodable, Sendable {
        public var boxW: Double
        public var boxH: Double
        public var d: String
        enum CodingKeys: String, CodingKey { case boxW = "box_w", boxH = "box_h", d }
    }

    public struct CloudPlacement: Decodable, Sendable {
        public var shape: String
        public var x: Double
        public var y: Double
        public var w: Double
        public var tone: String
        public var opacity: Double
    }

    public struct Tone: Decodable, Sendable {
        public var day: Double
        public var night: Double
    }

    public struct Clouds: Decodable, Sendable {
        public var shapes: [String: CloudShape]
        public var layouts: [String: [CloudPlacement]]
        public var layoutsWide: [String: [CloudPlacement]]
        public var tones: [String: Tone]

        enum CodingKeys: String, CodingKey { case shapes, layouts, layoutsWide = "layouts_wide", tones }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            shapes = try c.decode([String: CloudShape].self, forKey: .shapes)
            layouts = try c.decode([String: [CloudPlacement]].self, forKey: .layouts)
            layoutsWide = try c.decode([String: [CloudPlacement]].self, forKey: .layoutsWide)
            // `tones` also carries an "about" string; keep only the tone objects.
            let raw = try c.decode([String: ToneOrText].self, forKey: .tones)
            tones = raw.compactMapValues { if case let .tone(t) = $0 { return t } else { return nil } }
        }

        private enum ToneOrText: Decodable {
            case tone(Tone), text
            init(from decoder: Decoder) throws {
                if let t = try? Tone(from: decoder) { self = .tone(t) } else { self = .text }
            }
        }
    }

    public var hill: Hill
    public var clouds: Clouds

    public static let shared: SkyAssets = {
        do {
            return try SkyAssets(bundle: MeanwhileKit.bundle)
        } catch {
            fatalError("assets/sky JSON missing or invalid in MeanwhileKit: \(error)")
        }
    }()

    public init(bundle: Bundle) throws {
        func load(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name])
            }
            return try Data(contentsOf: url)
        }
        hill = try JSONDecoder().decode(Hill.self, from: load("horizon.v1"))
        clouds = try JSONDecoder().decode(Clouds.self, from: load("clouds.v1"))
    }
}
