import Foundation

/// assets/sky/sky.v3.json: shapes and motion of sky art v3, shared with the web renderer.
public struct SkyArt: Decodable, Sendable {
    public struct Design: Decodable, Sendable {
        public var w: Double
        public var size: Double
        public var stillS: Double
        enum CodingKeys: String, CodingKey { case w, size, stillS = "still_s" }
    }

    public struct Weather: Decodable, Sendable {
        public var up: [String]?
        public var low: [String]?
        public var size: Double?
        public var speed: Double?
        public var rain: [Double]?
        public var snow: [Double]?
        public var flake: Double?
        public var snowWind: Bool?
        public var hail: Bool?
        public var flash: Bool?
        public var glaze: Bool?
        public var wind: Bool?
        public var storm: Bool?
        public var heat: Bool?
        public var fog: Double?
        public var hideBodies: Bool?
        enum CodingKeys: String, CodingKey {
            case up, low, size, speed, rain, snow, flake, hail, flash, glaze, wind, storm, heat, fog
            case snowWind = "snow_wind", hideBodies = "hide_bodies"
        }
    }

    public struct Bodies: Decodable, Sendable {
        public var sun: [String: String]
        public var sunR: Double
        public var heatScale: Double
        public var halo: Double
        public var haloOpacity: Double
        public var moon: String
        public var moonR: Double
        public var moonDarkOpacity: Double
        public var stars: Double
        public var starOpacity: Double
        public var starRows: Double
        public var starCols: Double
        public var starTop: Double
        enum CodingKeys: String, CodingKey {
            case sun, halo, moon, stars
            case sunR = "sun_r", heatScale = "heat_scale", haloOpacity = "halo_opacity", moonR = "moon_r"
            case moonDarkOpacity = "moon_dark_opacity", starOpacity = "star_opacity", starRows = "star_rows"
            case starCols = "star_cols", starTop = "star_top"
        }
    }

    public struct Thunder: Decodable, Sendable {
        public var bolt: String
        public var boltScale: Double
        public var flash: Double
        public var flashColour: String
        public var path: String
        enum CodingKeys: String, CodingKey {
            case bolt, flash, path, boltScale = "bolt_scale", flashColour = "flash_colour"
        }
    }

    public struct Hail: Decodable, Sendable {
        public var count: Double
        public var size: Double
        public var resting: Int
        public var colour: String
        public var edge: String
    }

    public struct Ground: Decodable, Sendable {
        public struct Tinted: Decodable, Sendable {
            public var day: String
            public var night: String
            public var mix: Double
            public var farMix: Double?
            enum CodingKeys: String, CodingKey { case day, night, mix, farMix = "far_mix" }
        }
        public struct City: Decodable, Sendable {
            public struct Block: Decodable, Sendable {
                public var x: Double, w: Double, h: Double
                public var dome: Bool
                public init(from decoder: Decoder) throws {
                    var c = try decoder.unkeyedContainer()
                    x = try c.decode(Double.self)
                    w = try c.decode(Double.self)
                    h = try c.decode(Double.self)
                    dome = (c.isAtEnd ? nil : try c.decode(String.self)) == "dome"
                }
            }
            public var day: String
            public var night: String
            public var mix: Double
            public var desat: Double
            public var base: Double
            public var lights: Int
            public var light: String
            public var blocks: [Block]
        }
        public var arc: [Double]
        public var farMix: Double
        public var sea: Tinted
        public var sand: Tinted
        public var city: City
        enum CodingKeys: String, CodingKey { case arc, sea, sand, city, farMix = "far_mix" }
    }

    public var design: Design
    public var weather: [String: Weather]
    public var clouds: [String: Double]
    public var lanes: [String: Double]
    public var bodies: Bodies
    public var rain: [String: Double]
    public var snow: [String: Double]
    public var fog: [String: Double]
    public var thunder: Thunder
    public var hail: Hail
    public var heat: [String: Double]
    public var glaze: String
    public var ground: Ground

    public init(data: Data) throws {
        self = try JSONDecoder().decode(SkyArt.self, from: data)
    }
}
