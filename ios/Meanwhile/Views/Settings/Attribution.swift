import Foundation

/// Data sources credited in About (spec §5). Names, links and licences are identifiers, not copy.
struct Attribution: Identifiable, Equatable {
    var id: String { name }
    var name: String
    var url: URL
    var licence: String

    static let all: [Attribution] = [
        Attribution(name: "Open-Meteo", url: URL(string: "https://open-meteo.com")!, licence: "CC BY 4.0"),
        Attribution(name: "MET Norway", url: URL(string: "https://www.met.no/en")!, licence: "CC BY 4.0"),
        Attribution(name: "GeoNames", url: URL(string: "https://www.geonames.org")!, licence: "CC BY 4.0"),
        Attribution(name: "Nager.Date", url: URL(string: "https://date.nager.at")!, licence: "MIT"),
    ]
}
