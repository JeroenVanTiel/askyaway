import Foundation
import Observation
import MeanwhileKit

/// On-device city search (REQ-PLC-002): the bundled index is loaded once off the main thread and
/// every keystroke is matched locally. Nothing is sent over the network.
@MainActor
@Observable
final class CitySearchModel {
    var query = "" {
        didSet { if query != oldValue { selected = nil; update() } }
    }
    private(set) var results: [CityResult] = []
    private(set) var selected: CityResult?
    private(set) var search: CitySearch?
    @ObservationIgnored private let limit: Int

    init(limit: Int = 5) {
        self.limit = limit
    }

    func load() async {
        guard search == nil else { return }
        search = try? await CityIndexLoader.shared.load()
        update()
    }

    func select(_ city: CityResult) {
        query = city.name
        selected = city
        results = []
    }

    private func update() {
        guard selected == nil, let search else { results = []; return }
        results = search.search(query, limit: limit)
    }
}
