import Foundation
import SwiftData

/// Reads places for the widget's place picker (T070) from the shared SwiftData store in the app
/// group. Local only: nothing here touches the network, so display names never leave the device
/// (REQ-PLC-001, REQ-PLC-004).
public enum WidgetPlaces {
    /// The app group store, opened read-mostly by the extension.
    @MainActor
    public static func container() throws -> ModelContainer {
        try PlaceStore.makeContainer()
    }

    /// All places in the app's display order.
    public static func all(in container: ModelContainer, includePhotos: Bool = false) throws -> [WidgetPlace] {
        let context = ModelContext(container)
        let places = try context.fetch(FetchDescriptor<Place>(sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)]))
        return places.map { WidgetPlace($0, includePhoto: includePhotos) }
    }

    public static func places(ids: [String], in container: ModelContainer) throws -> [WidgetPlace] {
        let all = try all(in: container)
        return ids.compactMap { id in all.first { $0.id == id } }
    }

    /// Places whose display name or city contains `text` (case and diacritic insensitive).
    public static func places(matching text: String, in container: ModelContainer) throws -> [WidgetPlace] {
        let query = text.trimmingCharacters(in: .whitespaces)
        let all = try all(in: container)
        guard !query.isEmpty else { return all }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return all.filter { $0.name.range(of: query, options: options) != nil || $0.city.name.range(of: query, options: options) != nil }
    }

    /// The configured place, refreshed from the store (renamed or moved places stay current). With
    /// nothing chosen, or the chosen place deleted, the first place; nil when there are none.
    public static func resolve(id: String?, in container: ModelContainer) throws -> WidgetPlace? {
        let all = try all(in: container, includePhotos: true)
        if let id, let place = all.first(where: { $0.id == id }) { return place }
        return all.first
    }
}
