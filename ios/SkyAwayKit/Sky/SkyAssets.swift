import Foundation

extension SkyArt {
    /// assets/sky/sky.v3.json from the SkyAwayKit bundle (shared with the web renderer).
    public static let shared: SkyArt = {
        guard let url = SkyAwayKit.bundle.url(forResource: "sky.v3", withExtension: "json"),
              let data = try? Data(contentsOf: url), let art = try? SkyArt(data: data) else {
            fatalError("assets/sky/sky.v3.json missing or invalid in SkyAwayKit")
        }
        return art
    }()
}
